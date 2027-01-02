package game

import (
	"encoding/json"
	"fmt"
	"os"
	"slices"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type ArenaConfig struct {
	Free, Fee, Band, Seconds int
	Tiers                    []struct{ End, Gold int }
}

func (c *Content) loadArena(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	a := &c.Arena
	if err := readYAML(path, a); err != nil {
		return err
	}
	if a.Free < 0 || a.Fee <= 0 || a.Band < 3 || a.Band > 1000 || a.Seconds < 10 || a.Seconds > 600 || len(a.Tiers) == 0 {
		return fmt.Errorf("arena.yaml: invalid economy, duration or rank band")
	}
	last := 0
	for _, t := range a.Tiers {
		if t.End <= last || t.Gold <= 0 {
			return fmt.Errorf("arena.yaml: invalid reward tier")
		}
		last = t.End
	}
	return nil
}
func (c ArenaConfig) reward(rank int) int {
	for _, t := range c.Tiers {
		if rank > 0 && rank <= t.End {
			return t.Gold
		}
	}
	return 0
}
func arenaEntry(a store.ArenaRow, i int) proto.RankEntry {
	p := a.Defense
	return proto.RankEntry{Rank: i + 1, Points: a.Points, Name: p.Name, Class: p.Class, Power: p.Power, Level: p.Level, Rebirth: p.Rebirth}
}
func (r *Realm) arenaBoard(now time.Time) []proto.RankEntry {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || c.Arena.Band == 0 {
		return nil
	}
	if len(c.Ladder.Divisions) > 0 {
		if err := db.SettleLadder(ladderSeason(now), c.Ladder.reward); err != nil {
			r.log.Error("ladder settlement", "err", err)
		}
	}
	if err := db.SettleFive(now.Unix()); err != nil {
		r.log.Error("five settlement", "err", err)
	}
	tiers := c.Arena.Tiers
	if len(tiers) > 0 {
		if err := db.ArenaRewards(dailyDate(now), tiers[len(tiers)-1].End, c.Arena.reward); err != nil {
			r.log.Error("arena mail", "err", err)
		}
	}
	_, rows, err := db.ArenaWindow(0, rankBoardLimit)
	if err != nil {
		r.log.Error("arena board", "err", err)
		return nil
	}
	var out []proto.RankEntry
	for i, a := range rows {
		out = append(out, arenaEntry(a, i))
	}
	return out
}
func (w *World) publishDefense(e *Entity) {
	db, ok := w.players.(*store.SQLiteStore)
	if !ok || w.content == nil || w.content.Arena.Band == 0 || e.AccountID == 0 {
		return
	}
	p := w.snapshotPlayer(e)
	p.Inventory = nil
	p.Vault = nil
	p.Quests = nil
	p.Gold = 0
	p.PKCount = 0
	if err := db.ArenaSnapshot(p, dailyDate(time.Now())); err != nil {
		w.log.Error("arena defense", "err", err)
	}
}
func (e *Entity) arenaPrice(c ArenaConfig, now time.Time) (free, fee int) {
	if day := dailyDate(now); e.arenaUsage.Day != day {
		e.arenaUsage = store.TowerProgress{Day: day}
	}
	free = max(0, c.Free-e.arenaUsage.Used)
	if free == 0 {
		fee = c.Fee
	}
	return
}
func arenaDelta(a, b int, win bool) int {
	// Bounded Elo-lite: upset wins pay more, losses cost at most twelve.
	bias := max(-6, min(6, (b-a)/50))
	if win {
		return 16 + bias
	}
	return -8 + bias*2/3
}
func arenaSample(rows []store.ArenaRow, me, band int, roll func(int) int) []proto.RankEntry {
	pool := []proto.RankEntry{}
	for i := max(0, me-band); i < min(len(rows), me+band+1); i++ {
		if i != me {
			p := arenaEntry(rows[i], i)
			p.ID = rows[i].ID
			pool = append(pool, p)
		}
	}
	n := min(3, len(pool))
	for i := 0; i < n; i++ {
		j := i + roll(len(pool)-i)
		pool[i], pool[j] = pool[j], pool[i]
	}
	for i := range pool[:n] {
		pool[i].WinDelta = arenaDelta(rows[me].Points, pool[i].Points, true)
		pool[i].LossDelta = arenaDelta(rows[me].Points, pool[i].Points, false)
	}
	return pool[:n]
}
func (w *World) onArena(sess *net.Session, f proto.Frame) {
	var req proto.ArenaRequest
	if json.Unmarshal(f.Payload, &req) != nil {
		req.Action = ""
	}
	w.post(func(w *World) {
		e := w.playerOf(sess)
		if e == nil {
			return
		}
		w.arenaAction(e, req, f.Seq)
	})
}
func (w *World) arenaAction(e *Entity, q proto.ArenaRequest, seq uint32) {
	if w.duel != nil {
		if q.Action == "leave" {
			w.finishArena(false, time.Now())
		}
		return
	}
	if q.Action == "watch" && w.realm != nil {
		w.send(e, proto.CmdS2CArenaState, seq, map[string]any{"broadcasts": w.realm.arenaBroadcasts(q.Target)})
		return
	}
	s := proto.ArenaState{Choices: []proto.RankEntry{}}
	reply := func(msg string) { s.Msg = msg; w.send(e, proto.CmdS2CArenaState, seq, s) }
	db, ok := w.players.(*store.SQLiteStore)
	if !ok || w.content == nil || w.content.Arena.Band == 0 || w.realm == nil {
		reply("竞技场暂未开放")
		return
	}
	if q.Action == "five" || q.Action == "fiveStart" || q.Action == "fiveBet" {
		state := w.fiveAction(db, e, q, time.Now())
		w.send(e, proto.CmdS2CArenaState, seq, map[string]any{"five": state})
		return
	}
	if q.Action == "trio" || q.Action == "trioFight" {
		state := w.trioAction(db, e, q, time.Now())
		w.send(e, proto.CmdS2CArenaState, seq, map[string]any{"trio": state})
		return
	}
	if q.Action == "season" {
		s.Season = w.arenaSeasonBoard(e.AccountID, time.Now())
		reply("")
		return
	}
	c := w.content.Arena
	s.Band, s.Seconds, s.Power = c.Band, c.Seconds, w.combatPower(e)
	s.Free, s.Fee = e.arenaPrice(c, time.Now())
	s.Daily = c.Free
	s.PaidFee = c.Fee
	s.PaidUsed = max(0, e.arenaUsage.Used-c.Free)
	s.Rewards = make([]proto.ArenaReward, 0, len(c.Tiers))
	for _, tier := range c.Tiers {
		s.Rewards = append(s.Rewards, proto.ArenaReward{Rank: tier.End, Gold: tier.Gold})
	}
	start, rows, err := db.ArenaWindow(e.AccountID, c.Band)
	me, target := -1, -1
	for i, a := range rows {
		if a.ID == e.AccountID {
			me = i
		}
		if a.ID == q.Target {
			target = i
		}
	}
	if err != nil || me < 0 {
		reply("榜单暂不可用")
		return
	}
	if l := w.content.Ladder; len(l.Divisions) > 0 {
		now := time.Now()
		p, err := db.ProjectLadder(ladderSeason(now), e.AccountID, func(p store.LadderProgress) store.LadderProgress { return l.project(p, now.In(shanghai).Day()) })
		if err != nil {
			reply("天梯暂不可用")
			return
		}
		s.Ladder = l.state(p, now)
	}
	s.Rank, s.Points = start+me+1, rows[me].Points
	offered := slices.Contains(e.arenaChoices[:], q.Target)
	s.Choices = arenaSample(rows, me, c.Band, w.rollIntn)
	e.arenaChoices = [3]int64{}
	for i, p := range s.Choices {
		s.Choices[i].Rank += start
		e.arenaChoices[i] = p.ID
	}
	switch q.Action {
	case "info", "refresh":
		reply("")
		return
	case "challenge":
	default:
		reply(msgBadPayload)
		return
	}
	if !offered || target < 0 || target == me || target < me-c.Band || target > me+c.Band {
		reply("排名已变动，请重新选择")
		return
	}
	if w.instance || e.Dead || w.trades[e.ID] != nil {
		reply("请先复活、退出副本或结束交易")
		return
	}
	if s.Fee != q.Fee || e.Gold < s.Fee {
		reply("金币不足或费用已变更")
		return
	}
	if !w.realm.npcUpdateMu.TryLock() {
		reply("副本繁忙")
		return
	}
	a, err := w.realm.createInstanceLocked(kindDevilSquare, func(a *World) { a.duel = &arenaRun{defense: rows[target].Defense, db: db} })
	w.realm.npcUpdateMu.Unlock()
	if err != nil {
		reply("副本不可用")
		return
	}
	next := *e
	next.Gold -= s.Fee
	next.arenaUsage.Used++
	w.gainPass(&next, time.Now(), "arena", 1)
	if err := w.persistBag(&next); err != nil {
		w.realm.DestroyInstance(a)
		reply("保存失败")
		return
	}
	*e = next
	if !w.transfer(e, a, 20, 7) {
		w.realm.DestroyInstance(a)
	}
}

type arenaRun struct {
	defense               store.PlayerData
	db                    *store.SQLiteStore
	player, bot           *Entity
	deadline, exit, ready time.Time
	score                 [2]int
	last                  proto.ArenaLive
}

const arenaTpl = -9 // hostile targeting, class model rather than a monster asset
func (w *World) startDuel(e *Entity) {
	r := w.duel
	r.player = e
	r.deadline = time.Now().Add(time.Duration(w.content.Arena.Seconds) * time.Second)
	b := &Entity{ID: w.allocID(), Speed: tilePerSec}
	w.applyPlayerData(b, r.defense)
	b.Kind = "monster"
	b.TplID = arenaTpl
	b.X, b.Y = 20, 12
	b.HP, b.MP = b.MaxHP, b.MaxMP
	// Allow map loading before the first AI attack.
	b.LastAttack = time.Now().Add(3 * time.Second)
	r.bot = b
	w.entities[b.ID] = b
	w.grid.Add(b.ID, b.X, b.Y)
	w.broadcastSpawn(b)
	w.publishArena(time.Now(), "")
}
func (w *World) tickArena(now time.Time) {
	r := w.duel
	b, p := r.bot, r.player
	if b == nil {
		return
	}
	if !r.exit.IsZero() {
		if !now.Before(r.exit) && w.entities[p.ID] != nil {
			w.returnHome(p)
		}
		return
	}
	if now.Before(r.ready) {
		return
	}
	if !r.ready.IsZero() {
		r.ready = time.Time{}
		p.Invulnerable, b.Invulnerable = false, false
	}
	w.publishArena(now, "")
	if !now.Before(r.deadline) {
		w.arenaPoint(false, now)
		return
	}
	if petrified(b, now) || now.Sub(b.LastAttack) < w.effectiveSkillCD(b, w.content.Skills[0]) {
		return
	}
	distance := chebyshevXY(b.X, b.Y, p.X, p.Y)
	var best SkillTpl
	var mult, priority float64
	for _, s := range w.content.Skills {
		if !hasLearnedSkill(b, s.ID) || !w.content.allowsClass(s.Classes, b.Class) || (s.Ultimate && b.Level < s.ReqLevel) {
			continue
		}
		s = w.castSkill(b, s)
		if s.MP > b.MP || now.Before(w.skillReady(b, s)) {
			continue
		}
		m := effectiveMult(s.Mult, skillLevel(b, s.ID))
		score := m
		switch s.Kind {
		case "heal":
			if b.HP*2 > b.MaxHP {
				continue
			}
			score = 10
		case "buff":
			if shieldActive(b, now) {
				continue
			}
			score = 8
		case "magic", "phys", "dot", "":
			if distance > w.effectiveSkillRange(b, s) {
				continue
			}
		default:
			continue
		}
		if score > priority || score == priority && s.ID > best.ID {
			best, mult, priority = s, m, score
		}
	}
	if priority == 0 {
		w.chaseStep(b, p)
		return
	}
	b.LastAttack = now
	b.SkillCD[best.ID] = now
	if best.Ultimate {
		b.ultimateReady = now.Add(w.effectiveSkillCD(b, best))
	}
	b.MP -= best.MP
	switch best.Kind {
	case "heal":
		w.applyHeal(b, b, best.ID, healAmount(b.Matk, mult, best.HealFlat))
	case "buff":
		b.ShieldPct, b.ShieldSkill = best.ShieldPct, best.ID
		b.ShieldUntil = now.Add(time.Duration(best.DurationMs) * time.Millisecond)
	case "dot":
		w.applyPoison(b, p, best, mult, now)
	default:
		w.strike(b, p, best, mult, now)
	}
}
func (w *World) finishArena(win bool, now time.Time) {
	r := w.duel
	if r.player == nil || !r.exit.IsZero() {
		return
	}
	r.exit = now.Add(4 * time.Second)
	if !win {
		r.score[1] = 2
	} // surrender/disconnect forfeits the series
	p := r.player
	for _, e := range []*Entity{p, r.bot} {
		e.Invulnerable = true
		clearCombatStatus(e)
		e.Path = nil
		e.PathIdx = 0
	}
	p.HP = max(1, p.HP)
	s := proto.ArenaState{Active: true, Result: "失败"}
	var advance func(*store.LadderProgress)
	if l := w.content.Ladder; len(l.Divisions) > 0 {
		advance = func(progress *store.LadderProgress) {
			l.play(progress, now.In(shanghai).Day(), win)
			s.Ladder = l.state(*progress, now)
		}
	}
	delta, err := r.db.ArenaScore(p.AccountID, r.defense.AccountID, func(a, b int) int { return arenaDelta(a, b, win) }, ladderSeason(now), advance, len(w.content.ArenaSeason) > 0)
	s.Delta = delta
	if win {
		s.Result = "胜利"
		if err == nil {
			p.ach.Wins++
			p.gainHonor(w.content.Honor.Arena)
			p.dirty = true
			if before, rows, err := r.db.ArenaWindow(p.AccountID, 0); err == nil && len(rows) > 0 && rows[0].ID == p.AccountID && (p.ach.Rank == 0 || before+1 < p.ach.Rank) {
				p.ach.Rank = before + 1
			}
		}
	}
	if err != nil {
		w.log.Error("arena result", "err", err)
		s.Ladder = nil
		s.Msg = "积分结算失败"
		s.Delta = 0
	} else {
		w.settleStreak(p, win, now)
		w.savePlayer(p)
	}
	w.publishArena(now, s.Result)
	s.Live = &r.last
	w.send(p, proto.CmdS2CArenaState, 0, s)
}
