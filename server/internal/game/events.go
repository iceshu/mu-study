package game

import (
	"encoding/json"
	"fmt"
	"slices"
	"sort"
	"sync"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

// Blood Castle (血色城堡) and Devil Square (恶魔广场).
//
// The event manager is one goroutine on the realm that only keeps time:
// when an event's entrance opens it starts a fresh instance World, says so
// to everyone, and later forgets the run. Everything inside the instance
// (waves, the castle gate, scores, rewards, sending players home) runs on
// that instance's own goroutine through World.OnTick and World.OnKill.

const (
	kindBloodCastle = "bloodcastle"
	kindDevilSquare = "devilsquare"

	// eventGrace is when the manager drops a run it never saw finish.
	eventGrace = time.Minute

	msgEventClosed = "event closed"
)

// Blood Castle layout, from tools/mapgen (bloodcastle): players arrive at
// the south end, kill their way up the corridor, break the gate that closes
// row 50, beat the boss in the crystal room, then shatter the crystal.
var (
	bcWaveArea    = [4]int{10, 14, 19, 46} // x0, y0, x1, y1
	bcGateRow     = 50
	bcGateX0      = 13
	bcGateX1      = 17
	bcRoomArea    = [4]int{7, 71, 22, 85}
	bcBossAt      = Point{X: 15, Y: 76}
	bcCrystalAt   = Point{X: 15, Y: 82}
	bcWaveAlive   = 8
	bcRoomGuards  = 6
	bcGateTpl     = 26
	bcCrystalTpl  = 27
	bcBossTpl     = 28
	bcWaveTpls    = []int{24, 24, 25}
	bcWinExp      = 3000
	bcWinGold     = 3000
	dsArena       = [4]int{5, 9, 34, 34}
	dsAlive       = 14
	dsBossAt      = Point{X: 20, Y: 26}
	dsBossTpl     = 32
	dsBossScore   = 10
	dsWaveTpls    = []int{29, 29, 30, 31}
	dsExpPerScore = 60
	dsGoldPer     = 30
)

// EventDef is one row of configs/events.yaml. Times are seconds. Runs start
// OffsetSec after the server starts and repeat every EverySec: the entrance
// is open for OpenSec, then the event runs for DurationSec.
type EventDef struct {
	ID          string `yaml:"id"`
	Name        string `yaml:"name"`
	Kind        string `yaml:"kind"`
	Map         string `yaml:"map"`
	MinLevel    int    `yaml:"minLevel"`
	EverySec    int    `yaml:"everySec"`
	OffsetSec   int    `yaml:"offsetSec"`
	OpenSec     int    `yaml:"openSec"`
	DurationSec int    `yaml:"durationSec"`
	EntryX      int    `yaml:"entryX"`
	EntryY      int    `yaml:"entryY"`
	// Kills is Blood Castle's kill goal before the gate can be attacked.
	Kills int `yaml:"kills"`
	// LingerSec keeps a finished run open so players read the result
	// before they are sent home. Default 15.
	LingerSec int `yaml:"lingerSec"`
}

// LoadEvents reads configs/events.yaml.
func LoadEvents(path string) ([]EventDef, error) {
	var f struct {
		Events []EventDef `yaml:"events"`
	}
	if err := readYAML(path, &f); err != nil {
		return nil, err
	}
	seen := map[string]bool{}
	for i := range f.Events {
		d := &f.Events[i]
		if d.LingerSec <= 0 {
			d.LingerSec = 15
		}
		switch {
		case d.ID == "" || d.Name == "" || d.Map == "" || seen[d.ID]:
			return nil, fmt.Errorf("event %q is incomplete or duplicate", d.ID)
		case d.Kind != kindBloodCastle && d.Kind != kindDevilSquare:
			return nil, fmt.Errorf("event %s has unknown kind %q", d.ID, d.Kind)
		case d.OpenSec <= 0 || d.DurationSec <= 0 || d.OffsetSec < 0:
			return nil, fmt.Errorf("event %s has bad times", d.ID)
		case d.EverySec < d.OpenSec+d.DurationSec+int((eventGrace/time.Second)):
			return nil, fmt.Errorf("event %s repeats before a run can finish", d.ID)
		case d.Kind == kindBloodCastle && d.Kills <= 0:
			return nil, fmt.Errorf("event %s needs a kill goal", d.ID)
		}
		seen[d.ID] = true
	}
	return f.Events, nil
}

func secs(n int) time.Duration { return time.Duration(n) * time.Second }

// window is the run that is open or running at now, or else the next one.
func (d EventDef) window(origin, now time.Time) (opens, starts, ends time.Time) {
	first := origin.Add(secs(d.OffsetSec))
	opens = first
	if now.After(first) {
		k := now.Sub(first) / secs(d.EverySec)
		opens = first.Add(k * secs(d.EverySec))
		if !now.Before(opens.Add(secs(d.OpenSec + d.DurationSec))) {
			opens = opens.Add(secs(d.EverySec))
		}
	}
	starts = opens.Add(secs(d.OpenSec))
	return opens, starts, starts.Add(secs(d.DurationSec))
}

func windowState(opens, starts, ends, now time.Time) string {
	switch {
	case now.Before(opens) || !now.Before(ends):
		return "closed"
	case now.Before(starts):
		return "open"
	default:
		return "running"
	}
}

type eventRun struct {
	def                 EventDef
	world               *World
	opens, starts, ends time.Time
	started             bool
}

type eventManager struct {
	r        *Realm
	defs     []EventDef
	origin   time.Time
	stop     chan struct{}
	stopOnce sync.Once
	done     chan struct{}

	mu   sync.Mutex
	runs map[string]*eventRun
}

func newEventManager(r *Realm, defs []EventDef, origin time.Time) *eventManager {
	return &eventManager{r: r, defs: defs, origin: origin, runs: map[string]*eventRun{},
		stop: make(chan struct{}), done: make(chan struct{})}
}

func (m *eventManager) loop() {
	defer close(m.done)
	t := time.NewTicker(time.Second)
	defer t.Stop()
	for {
		select {
		case <-m.stop:
			return
		case now := <-t.C:
			m.tick(now)
		}
	}
}

// tick opens, starts, and retires runs. It never touches instance state.
func (m *eventManager) tick(now time.Time) {
	changed := false
	for _, d := range m.defs {
		opens, starts, ends := d.window(m.origin, now)
		m.mu.Lock()
		run := m.runs[d.ID]
		m.mu.Unlock()
		if run != nil && !now.Before(run.ends.Add(eventGrace)) {
			m.r.DestroyInstance(run.world)
			m.setRun(d.ID, nil)
			run, changed = nil, true
		}
		if windowState(opens, starts, ends, now) != "closed" && (run == nil || !run.opens.Equal(opens)) {
			w, err := m.r.CreateInstance(d.Map, func(w *World) { newEventScript(w, d, starts, ends) })
			if err != nil {
				m.r.log.Error("event instance", "event", d.ID, "err", err)
				continue
			}
			run = &eventRun{def: d, world: w, opens: opens, starts: starts, ends: ends}
			m.setRun(d.ID, run)
			changed = true
			m.r.Announce(fmt.Sprintf("「%s」入口开放了！到勇者大陆找%s进入，%d 秒后开始。",
				d.Name, m.r.eventNPCName(d.ID), int(starts.Sub(now).Round(time.Second)/time.Second)), "event")
		}
		if run != nil && !run.started && !now.Before(run.starts) {
			m.mu.Lock()
			run.started = true
			m.mu.Unlock()
			changed = true
			m.r.Announce(fmt.Sprintf("「%s」开始了！", d.Name), "event")
		}
	}
	if changed {
		m.r.broadcast(proto.CmdS2CEventSchedule, m.schedule(now))
	}
}

func (m *eventManager) setRun(id string, run *eventRun) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if run == nil {
		delete(m.runs, id)
		return
	}
	m.runs[id] = run
}

func (m *eventManager) schedule(now time.Time) proto.EventSchedule {
	out := proto.EventSchedule{Events: []proto.EventSlot{}}
	for _, d := range m.defs {
		opens, starts, ends := d.window(m.origin, now)
		slot := proto.EventSlot{
			Preview: d.preview(), ID: d.ID, Name: d.Name, State: windowState(opens, starts, ends, now),
			OpensAt: opens.UnixMilli(), StartsAt: starts.UnixMilli(), EndsAt: ends.UnixMilli(), MinLevel: d.MinLevel,
		}
		if m.r != nil {
			if c := m.r.currentContent(); c != nil {
				for _, npc := range c.SnapshotNPCs() {
					if npc.Type == "event" && npc.EventID == d.ID {
						slot.NpcID, slot.Map, slot.X, slot.Y, slot.Range = npc.ID, npc.Map, npc.X, npc.Y, talkRange
						break
					}
				}
			}
		}
		out.Events = append(out.Events, slot)
	}
	return out
}

// enterable returns the run whose entrance is open now.
func (m *eventManager) enterable(id string, now time.Time) (*eventRun, string) {
	m.mu.Lock()
	defer m.mu.Unlock()
	run := m.runs[id]
	if run == nil || now.Before(run.opens) || !now.Before(run.starts) {
		return nil, msgEventClosed
	}
	return run, ""
}

func (r *Realm) eventNPCName(eventID string) string {
	if c := r.currentContent(); c != nil {
		for _, n := range c.SnapshotNPCs() {
			if n.Type == "event" && n.EventID == eventID {
				return n.Name
			}
		}
	}
	return "活动使者"
}

// ---- entering ----

func (w *World) onEventEnter(sess *net.Session, f proto.Frame) {
	var req proto.EventEnterReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CEventEnter, f.Seq, proto.EventEnterResult{OK: false, Msg: msgBadPayload})
		return
	}
	seq := f.Seq
	w.post(func(w *World) {
		e := w.playerOf(sess)
		run, msg := w.eventEntry(e, req)
		res := proto.EventEnterResult{OK: msg == "", Msg: msg, EventID: req.EventID}
		if res.OK {
			res.Msg = msgOK
			w.advanceGuide(e, guideEvent)
			w.gainPass(e, time.Now(), "event", 1)
		}
		_ = sess.Send(proto.CmdS2CEventEnter, seq, res)
		if run != nil {
			w.transfer(e, run.world, run.def.EntryX, run.def.EntryY)
		}
	})
}

// eventEntry checks a player at an event NPC while the entrance is open.
func (w *World) eventEntry(e *Entity, req proto.EventEnterReq) (*eventRun, string) {
	switch {
	case e == nil:
		return nil, msgNotInGame
	case w.realm == nil || w.realm.events == nil:
		return nil, msgEventClosed
	case w.instance:
		return nil, msgInEvent
	case e.Dead:
		return nil, msgDead
	}
	npc, tpl, ok := w.findNPC(req.NpcID)
	if !ok || tpl.Type != "event" || tpl.EventID != req.EventID {
		return nil, msgNotFound
	}
	if chebyshevXY(e.X, e.Y, npc.X, npc.Y) > talkRange {
		return nil, msgTooFar
	}
	run, msg := w.realm.events.enterable(req.EventID, time.Now())
	if msg != "" {
		return nil, msg
	}
	if e.Level < run.def.MinLevel {
		return nil, msgLevelLow
	}
	return run, ""
}

// ---- inside the instance ----

// eventScript lives on the instance goroutine only.
type eventScript struct {
	def          EventDef
	starts, ends time.Time
	phase        string
	kills, need  int
	score        map[int64]int
	gate         *Entity
	crystal      *Entity
	boss         *Entity
	bossSpawned  bool
	phaseTwo     bool
	wave         int
	nextWave     time.Time
	result       string
	closeAt      time.Time
	closed       bool
	lastPush     time.Time
	ready        bool
}

// newEventScript installs a run's script on its instance world.
func newEventScript(w *World, d EventDef, starts, ends time.Time) *eventScript {
	s := &eventScript{def: d, starts: starts, ends: ends, phase: "wait", need: d.Kills, score: map[int64]int{}}
	w.OnTick = s.tick
	w.OnKill = s.onKill
	w.OnDamage = s.damage
	return s
}

func (s *eventScript) tick(w *World, now time.Time) {
	if !s.ready {
		s.ready = true
		if s.def.Kind == kindBloodCastle {
			s.buildCastle(w)
		}
	}
	switch {
	case s.phase == "over":
		if !s.closed && !now.Before(s.closeAt) {
			s.closed = true
			w.realm.DestroyInstance(w)
		}
	case s.phase == "wait":
		if !now.Before(s.starts) {
			s.phase = "kill"
			if s.def.Kind == kindDevilSquare {
				s.phase = "fight"
			}
		}
	case !now.Before(s.ends):
		s.finish(w, now)
	case s.def.Kind == kindBloodCastle && s.phase == "kill":
		s.refill(w, now, 15*time.Second, bcWaveArea, bcWaveAlive, bcWaveTpls)
	case s.def.Kind == kindDevilSquare:
		s.refill(w, now, 10*time.Second, dsArena, dsAlive, dsWaveTpls)
		if !s.bossSpawned && !now.Before(s.starts.Add(s.ends.Sub(s.starts)/2)) {
			s.bossSpawned = true
			s.boss = w.spawnMonster(dsBossTpl, dsBossAt.X, dsBossAt.Y, -1, 0)
			w.announce(fmt.Sprintf("「%s」里出现了恶魔之王！", s.def.Name), "event")
		}
	}
	if now.Sub(s.lastPush) >= time.Second {
		s.lastPush = now
		s.push(w)
	}
}

// buildCastle closes the gate row and places the gate and the crystal, both
// untouchable until their phase.
func (s *eventScript) buildCastle(w *World) {
	w.blockers = map[Point]bool{}
	for x := bcGateX0; x <= bcGateX1; x++ {
		w.blockers[Point{X: x, Y: bcGateRow}] = true
	}
	s.gate = w.spawnMonster(bcGateTpl, (bcGateX0+bcGateX1)/2, bcGateRow, -1, 0)
	s.crystal = w.spawnMonster(bcCrystalTpl, bcCrystalAt.X, bcCrystalAt.Y, -1, 0)
	if s.gate != nil {
		s.gate.Invulnerable = true
	}
	if s.crystal != nil {
		s.crystal.Invulnerable = true
	}
}

// Replenish only at wave boundaries; surviving mobs count against the cap.
func (s *eventScript) refill(w *World, now time.Time, interval time.Duration, area [4]int, alive int, tpls []int) {
	if now.Before(s.nextWave) {
		return
	}
	s.wave = int(now.Sub(s.starts)/interval) + 1
	s.nextWave = s.starts.Add(time.Duration(s.wave) * interval)
	s.lastPush = time.Time{}
	elite := true
	n := 0
	for _, e := range w.entities {
		if e.Kind == "monster" && !e.Dead && e.SpawnIdx == -1 && slices.Contains(tpls, e.TplID) {
			n++
		}
	}
	for ; n < alive; n++ {
		x, y, ok := w.openTileIn(area)
		if !ok {
			return
		}
		tpl := tpls[w.rollIntn(len(tpls))]
		if elite {
			w.spawnElite(tpl, x, y, s.wave)
			elite = false
		} else {
			w.spawnMonster(tpl, x, y, -1, 4)
		}
	}
}

func (w *World) openTileIn(a [4]int) (int, int, bool) {
	for range 30 {
		x := a[0] + w.rollIntn(a[2]-a[0]+1)
		y := a[1] + w.rollIntn(a[3]-a[1]+1)
		if w.IsWalkable(x, y) {
			return x, y, true
		}
	}
	return 0, 0, false
}

func (s *eventScript) onKill(w *World, mob, killer *Entity) {
	if s.phase == "over" || s.phase == "wait" {
		return
	}
	if killer != nil && killer.Kind == "player" {
		bonus := 1
		if mob.TplID == dsBossTpl || mob.TplID == bcBossTpl {
			bonus = dsBossScore
		}
		s.score[killer.ID] += bonus
	}
	if s.def.Kind != kindBloodCastle {
		return
	}
	switch {
	case s.phase == "kill" && slices.Contains(bcWaveTpls, mob.TplID):
		s.kills++
		if s.kills >= s.need && s.gate != nil {
			s.phase = "gate"
			s.gate.Invulnerable = false
			s.tell(w, "城门的封印解除了，打破城门！")
		}
	case s.phase == "gate" && mob == s.gate:
		w.blockers = nil
		s.phase = "boss"
		s.boss = w.spawnMonster(bcBossTpl, bcBossAt.X, bcBossAt.Y, -1, 3)
		for range bcRoomGuards {
			if x, y, ok := w.openTileIn(bcRoomArea); ok {
				w.spawnMonster(bcWaveTpls[w.rollIntn(len(bcWaveTpls))], x, y, -1, 3)
			}
		}
		s.tell(w, "城门被打破了！血色巫师长守在水晶旁。")
	case s.phase == "boss" && mob == s.boss:
		s.phase = "crystal"
		if s.crystal != nil {
			s.crystal.Invulnerable = false
		}
		s.tell(w, "血色巫师长倒下了，打碎大天使水晶！")
	case s.phase == "crystal" && mob == s.crystal:
		s.win(w, killer)
	}
}

// win: everyone inside gets exp, gold, and a Jewel of Bless; whoever broke
// the crystal also gets a Jewel of Soul and a Jewel of Chaos.
func (s *eventScript) win(w *World, breaker *Entity) {
	for _, e := range w.playerEntities() {
		items := []int{tplBless}
		if e == breaker {
			items = append(items, tplSoul, tplChaos)
		}
		w.dailyAction(e, "event")
		w.circuitClear(e, kindBloodCastle, time.Now())
		e.ach.CastleWon = true
		e.dirty = true
		w.rewardNamed(e, bcWinExp, bcWinGold, items, s.def.Name)
	}
	name := "勇士们"
	if breaker != nil {
		name = "「" + breaker.Name + "」"
	}
	w.announce(fmt.Sprintf("%s打碎了「%s」的大天使水晶，夺回了大天使的武器！", name, s.def.Name), "event")
	s.end(time.Now(), "win")
}

// finish runs when time is up: Blood Castle fails, Devil Square ranks.
func (s *eventScript) finish(w *World, now time.Time) {
	if s.def.Kind == kindBloodCastle {
		s.end(now, "fail")
		return
	}
	ranked := s.ranking(w)
	for i, e := range ranked {
		score := s.score[e.ID]
		if score == 0 {
			continue
		}
		var items []int
		switch i {
		case 0:
			items = []int{tplBless, tplSoul, tplChaos}
		case 1:
			items = []int{tplBless, tplSoul}
		case 2:
			items = []int{tplBless}
		}
		w.dailyAction(e, "event")
		w.circuitClear(e, kindDevilSquare, now)
		e.ach.SquareBest = max(e.ach.SquareBest, score)
		e.dirty = true
		w.rewardNamed(e, score*dsExpPerScore, score*dsGoldPer, items, s.def.Name)
	}
	if len(ranked) > 0 && s.score[ranked[0].ID] > 0 {
		w.announce(fmt.Sprintf("「%s」结束，「%s」以 %d 分夺得第一！", s.def.Name, ranked[0].Name, s.score[ranked[0].ID]), "event")
	}
	s.end(now, "done")
}

func (s *eventScript) end(now time.Time, result string) {
	s.result = result
	s.phase = "over"
	s.closeAt = now.Add(secs(s.def.LingerSec))
	s.lastPush = time.Time{}
}

// ranking orders the players inside by score, best first.
func (s *eventScript) ranking(w *World) []*Entity {
	ps := w.playerEntities()
	sort.SliceStable(ps, func(i, j int) bool { return s.score[ps[i].ID] > s.score[ps[j].ID] })
	return ps
}

func (w *World) reward(e *Entity, exp, gold int, items []int) {
	w.rewardNamed(e, exp, gold, items, "活动")
}

// rewardNamed grants gold/exp/items; items that do not fit go to one system mail.
func (w *World) rewardNamed(e *Entity, exp, gold int, items []int, eventName string) {
	e.Gold += gold
	e.ach.Earned += gold
	var overflow []store.MailAttachment
	for _, tpl := range items {
		it := Item{TplID: tpl, Count: 1}
		if !w.addItem(e, it) {
			overflow = append(overflow, store.MailAttachment{TplID: tpl, Count: 1})
		}
	}
	if len(overflow) > 0 {
		w.sendSystemMail(e, mailRewardTitle(eventName),
			"背包已满，奖励已转入邮件，请打开收件箱领取。", overflow)
	}
	w.grantExp(e, exp)
	w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
}

func (s *eventScript) tell(w *World, text string) {
	w.sendAll(proto.CmdS2CSysNotice, proto.SysNotice{Text: text, Kind: "event"})
	s.lastPush = time.Time{}
}

// push sends every player inside their view of the event.
func (s *eventScript) push(w *World) {
	deadline := s.ends
	switch s.phase {
	case "wait":
		deadline = s.starts
	case "over":
		deadline = s.closeAt
	}
	ranked := s.ranking(w)
	for i, e := range ranked {
		w.send(e, proto.CmdS2CEventState, 0, proto.EventState{
			Encounter: s.encounter(), EventID: s.def.ID, Name: s.def.Name, Phase: s.phase, Text: s.text(),
			EndsAt: deadline.UnixMilli(), Kills: s.kills, Need: s.need,
			Score: s.score[e.ID], Rank: i + 1, Result: s.result,
		})
	}
}

func (s *eventScript) text() string {
	switch s.phase {
	case "wait":
		return "等待开始"
	case "kill":
		return fmt.Sprintf("消灭城堡里的怪物 %d/%d", s.kills, s.need)
	case "gate":
		return "打破城门"
	case "boss":
		return "击败血色巫师长"
	case "crystal":
		return "打碎大天使水晶"
	case "fight":
		return "消灭恶魔，分数越高奖励越好"
	}
	switch s.result {
	case "win":
		return "成功！即将返回勇者大陆"
	case "fail":
		return "时间到，挑战失败"
	}
	return "活动结束，即将返回勇者大陆"
}
