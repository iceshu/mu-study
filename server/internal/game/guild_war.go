package game

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"maps"
	"sort"
	"sync/atomic"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type GuildWarConfig struct {
	SiegeRules                                `yaml:",inline"`
	Start                                     string
	Minutes, Radius, Capture, Hold, Kill, Tax int
	Manual                                    bool
}

func LoadGuildWarConfig(path string) (GuildWarConfig, error) {
	var c GuildWarConfig
	if err := readYAML(path, &c); err != nil {
		return c, err
	}
	t, err := time.Parse("15:04", c.Start)
	if err != nil || c.Minutes < 1 || t.Hour()*60+t.Minute()+c.Minutes > 1440 || c.Radius < 1 || c.Radius > 6 || c.Capture < 1 || c.Hold < 1 || c.Kill < 1 || c.Tax < 1 {
		return c, fmt.Errorf("invalid guild war config %s", path)
	}
	return c, nil
}

// Return the current or next [start,end) window. Manual is a single boot run.
func (c GuildWarConfig) window(now, boot time.Time) (time.Time, time.Time) {
	now = now.In(shanghai)
	clock, _ := time.Parse("15:04", c.Start)
	start := time.Date(now.Year(), now.Month(), now.Day(), clock.Hour(), clock.Minute(), 0, 0, shanghai)
	d := time.Duration(c.Minutes) * time.Minute
	if c.Slots > 0 {
		start = start.AddDate(0, 0, (7-int(now.Weekday()))%7)
		if !now.Before(start.Add(d)) {
			start = start.AddDate(0, 0, 7)
		}
	} else if c.Manual && now.Before(boot.Add(d)) {
		start = boot.In(shanghai)
	} else if !now.Before(start.Add(d)) {
		start = start.AddDate(0, 0, 1)
	}
	return start, start.Add(d)
}

type warFlag struct {
	Repair     int   `json:"repair,omitempty"`
	MercGuild  int64 `json:"mercGuild,omitempty"`
	MercTime   int   `json:"mercTime,omitempty"`
	HP         int   `json:"hp,omitempty"`
	MaxHP      int   `json:"maxHp,omitempty"`
	X          int   `json:"x"`
	Y          int   `json:"y"`
	Owner      int64 `json:"owner"`
	Challenger int64 `json:"challenger"`
	Progress   int   `json:"progress"`
	Contested  bool  `json:"contested,omitempty"`
}
type warRank struct {
	ID    int64  `json:"id"`
	Name  string `json:"name"`
	Score int    `json:"score"`
}
type warState struct {
	Outpost    *battleOutpost `json:"outpost,omitempty"`
	Streak     int            `json:"streak,omitempty"`
	PointHonor int            `json:"pointHonor,omitempty"`
	Siege      *siegeReport   `json:"siege,omitempty"`
	SiegeRules
	Bids    []store.SiegeBid `json:"bids"`
	Ready   bool             `json:"ready"`
	Start   int64            `json:"start"`
	End     int64            `json:"end"`
	Now     int64            `json:"now"`
	Open    bool             `json:"open"`
	Inside  bool             `json:"inside"`
	Msg     string           `json:"msg"`
	Result  string           `json:"result"`
	Lord    store.CastleLord `json:"lord"`
	Flags   [3]warFlag       `json:"flags"`
	Scores  []warRank        `json:"scores"`
	Allies  []int64          `json:"allies,omitempty"`
	Revive  int64            `json:"revive"`
	Capture int              `json:"capture"`
	Radius  int              `json:"radius"`
	Kill    int              `json:"kill"`
	Hold    int              `json:"hold"`
	Tax     int              `json:"tax"`

	// Optional daily-war detail. Only sendWar fills in per-player values.
	HonorPerKill int           `json:"honorPerKill,omitempty"`
	MyKills      *int          `json:"myKills,omitempty"`
	kills        map[int64]int // immutable ordinary-war snapshot, never sent as a leaderboard
}

// Only the private Loren world's goroutine mutates a match. Other maps read
// immutable snapshots, never another world's entities or live score table.
type guildWar struct {
	battlefront
	siegeBattle
	cfg                    GuildWarConfig
	db                     *store.SQLiteStore
	world                  *World
	boot, start, end, next time.Time
	running                bool
	bids                   []store.SiegeBid
	flags                  [3]warFlag
	score                  map[int64]int
	kills                  map[int64]int
	names                  map[int64]string
	lord                   store.CastleLord
	view                   atomic.Pointer[warState]
}

func (r *Realm) startWar(c GuildWarConfig) error {
	db, ok := r.guilds.db.(*store.SQLiteStore)
	if !ok || r.terrains["loren"] == nil {
		return fmt.Errorf("guild war requires SQLite guilds and loren")
	}
	lord, err := db.LastLord()
	if err != nil {
		return err
	}
	a := &guildWar{cfg: c, db: db, boot: time.Now(), lord: lord}
	a.reset(a.boot)
	if err := a.loadBids(); err != nil {
		return err
	}
	a.publish()
	w, err := r.startWorld("loren", true, func(w *World) { a.world = w; w.war = a; w.safe = nil; w.OnTick = a.tick })
	if err != nil {
		return err
	}
	r.war = a
	r.instances[w] = struct{}{}
	return nil
}
func (a *guildWar) reset(now time.Time) {
	a.start, a.end = a.cfg.window(now, a.boot)
	a.running = false
	a.battlefront = battlefront{}
	a.bids = []store.SiegeBid{}
	a.flags = [3]warFlag{{X: 24, Y: 40}, {X: 40, Y: 40}, {X: 56, Y: 40}}
	a.resetSiege()
	a.score = map[int64]int{}
	a.kills = nil
	a.names = map[int64]string{}
}
func (a *guildWar) active(now time.Time) bool { return !now.Before(a.start) && now.Before(a.end) }
func warSpawn(id int64) (int, int)            { return 20 + int((id/2)%5)*10, 24 + int(id%2)*32 }
func (a *guildWar) publish() {
	rows := make([]warRank, 0, len(a.score))
	for id, n := range a.score {
		rows = append(rows, warRank{id, a.names[id], n})
	}
	sort.Slice(rows, func(i, j int) bool {
		if rows[i].Score == rows[j].Score {
			return rows[i].ID < rows[j].ID
		}
		return rows[i].Score > rows[j].Score
	})
	rules := a.cfg.SiegeRules
	if rules.Slots > 0 {
		rules.Gold = max(0, rules.Gold-a.lord.Rate/2)
	}
	a.view.Store(&warState{Outpost: a.outpostSnapshot(), kills: maps.Clone(a.kills), SiegeRules: rules, Bids: a.bids, Ready: a.running || a.cfg.Slots == 0, Start: a.start.Unix(), End: a.end.Unix(), Lord: a.lord, Flags: a.flags, Scores: rows, Capture: a.cfg.Capture, Radius: a.cfg.Radius, Kill: a.cfg.Kill, Hold: a.cfg.Hold, Tax: a.cfg.Tax})
}
func (w *World) refreshWarGuild(e *Entity) {
	if w.realm == nil || w.realm.war == nil {
		return
	}
	m, _ := w.realm.war.db.GetMember(context.Background(), e.AccountID)
	e.warGuild = m.GuildID
	if w.war != nil && e.warGuild != 0 {
		g, err := w.war.db.GetGuild(context.Background(), e.warGuild)
		if err != nil {
			e.warGuild = 0
			return
		}
		w.war.names[g.ID] = g.Name
		if _, ok := w.war.score[g.ID]; !ok {
			w.war.score[g.ID] = 0
			w.war.publish()
		}
	}
}
func (w *World) displayTitle(e *Entity) string {
	badge, title := w.advanceBadge(e), w.baseTitle(e)
	if badge != "" && title != "" {
		return badge + " · " + title
	}
	return badge + title
}

func (w *World) baseTitle(e *Entity) string {
	if e.warGuild != 0 && w.realm != nil && w.realm.war != nil && w.realm.war.view.Load().Lord.ID == e.warGuild {
		return "罗兰城主"
	}
	if w.realm != nil {
		if title := w.realm.ranks.hallTitle(e.AccountID, time.Now()); title != "" {
			return title
		}
	}
	title := w.title(e.ach).Title
	if title == "" && w.realm != nil && w.realm.ranks != nil {
		b := w.realm.ranks
		b.mu.RLock()
		if b.fiveMonth == ladderSeason(time.Now()) {
			title = b.fiveTitles[e.AccountID]
		}
		b.mu.RUnlock()
	}
	if title == "" && w.realm != nil && w.realm.mentors != nil {
		return w.realm.mentors.title(e.AccountID)
	}
	return title
}
func (w *World) sendWar(e *Entity, seq uint32, msg string) {
	s := *w.realm.war.view.Load()
	s.Now = time.Now().Unix()
	s.Open = s.Ready && s.Start <= s.Now && s.Now < s.End
	s.Msg = msg
	s.Inside = w.war != nil
	if s.Slots == 0 && w.content != nil {
		s.HonorPerKill = w.content.Honor.War
		kills := s.kills[e.AccountID]
		s.MyKills = &kills
	}
	if s.Inside {
		s.Streak = len(w.war.runs[e.AccountID])
		s.PointHonor = w.war.pointHonor[e.AccountID]
		if s.Slots > 0 && s.Open {
			s.Siege = w.war.report(e, time.Now())
		}
		for _, other := range w.entities {
			if other.warGuild == e.warGuild {
				s.Allies = append(s.Allies, other.ID)
			}
		}
		if e.Dead {
			s.Revive = e.ReviveAt.Unix() - s.Now
		}
	}
	w.send(e, proto.CmdS2CGuildWar, seq, s)
}
func (w *World) onGuildWar(sess *net.Session, f proto.Frame) {
	var q struct {
		Action string `json:"action"`
	}
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(sess)
		if e == nil {
			return
		}
		a := w.realm.war
		if q.Action == "season" {
			var board map[string]any
			if a != nil && w.content != nil {
				event, gold := store.WarSeason, w.content.WarSeason
				if a.cfg.Slots > 0 {
					event, gold = store.SiegeSeason, w.content.SiegeSeason
				}
				board = w.countSeasonBoard(event, gold, e.AccountID, time.Now())
			}
			w.send(e, proto.CmdS2CGuildWar, f.Seq, map[string]any{"season": board})
			return
		}
		if a == nil {
			return
		}
		msg := ""
		if q.Action == "bid" && a.cfg.Slots > 0 && e.warGuild != 0 {
			a.bid(w, e, f.Seq)
			return
		}
		if rate, ok := castleRates[q.Action]; ok && a.cfg.Slots > 0 {
			a.taxOrder(w, e, f.Seq, rate)
			return
		}
		if q.Action == "catapult" || q.Action == "ballista" || q.Action == "merc" || q.Action == "repair" {
			msg = "请先进入攻城战场"
			if w.war == a {
				msg = a.build(e, q.Action, time.Now())
			}
		}
		if q.Action == "enter" {
			s := a.view.Load()
			now := time.Now().Unix()
			switch {
			case w.instance || e.Dead:
				msg = "请在普通地图存活时参战"
			case e.warGuild == 0:
				msg = "请先加入战盟"
			case now < s.Start || now >= s.End || !s.Ready:
				msg = "尚未开战"
			case !s.qualified(e.warGuild):
				msg = "未取得本周攻城资格"
			default:
				x, y := warSpawn(e.warGuild)
				w.transfer(e, a.world, x, y)
				return
			}
		}
		w.sendWar(e, f.Seq, msg)
	})
}

// One uncontested guild advances per second. An empty/contested circle or
// a change of challenger breaks the streak. Ownership survives abandonment.
func (a *guildWar) step(players []*Entity) {
	if a.cfg.Slots > 0 {
		a.fireEngines()
	}
	// Resolve both gates before the crystal so neither side gets a tick advantage.
	for _, i := range [...]int{0, 2, 1} {
		f := &a.flags[i]
		crystal := i == 1 && a.cfg.Slots > 0
		if crystal && !a.hasGate(f.Owner) {
			f.Owner = 0
		}
		f.Contested = false
		var id int64
		for _, e := range players {
			dx, dy := e.X-f.X, e.Y-f.Y
			if e.Dead || e.warGuild == 0 || dx*dx+dy*dy > a.cfg.Radius*a.cfg.Radius {
				continue
			}
			if crystal && !a.hasGate(e.warGuild) {
				continue
			}
			if id != 0 && id != e.warGuild {
				f.Contested = true
				id = 0
				break
			}
			id = e.warGuild
		}
		pressure := 10
		if f.MaxHP > 0 {
			pressure = a.wallTick(i, players, id)
		}
		if id == f.Owner {
			id = 0
		}
		if id != 0 && f.HP > 0 {
			f.HP = max(0, f.HP-pressure)
			id = 0
		}
		if f.MaxHP > 0 && f.HP == 0 {
			f.MercGuild, f.MercTime = 0, 0
			f.Owner = 0
		}
		if id != f.Challenger {
			f.Challenger = id
			f.Progress = 0
		}
		if id != 0 {
			f.Progress++
			if f.Progress >= a.cfg.Capture {
				if a.cfg.Slots > 0 {
					a.captureMerit(players, f, id)
				}
				f.HP = f.MaxHP
				f.Owner = id
				f.Progress = 0
				f.Challenger = 0
			}
		}
		if f.Owner != 0 {
			if crystal {
				a.score[f.Owner] += a.cfg.Crystal
			} else {
				a.score[f.Owner] += a.cfg.Hold
			}
		}
	}
}
func (a *guildWar) tick(w *World, now time.Time) {
	if now.Before(a.next) {
		return
	}
	a.next = now.Truncate(time.Second).Add(time.Second)
	if !now.Before(a.end) {
		if a.running && !a.finish(w) {
			return
		}
		a.reset(now)
		a.publish()
	}
	if !a.active(now) {
		for _, e := range w.playerEntities() {
			w.returnHome(e)
		}
		return
	}
	if !a.running {
		if err := a.loadBids(); err != nil {
			w.log.Error("siege qualification", "err", err)
			return
		}
		a.running = true
		for _, b := range a.bids {
			a.score[b.ID] = 0
			a.names[b.ID] = b.Name
		}
		a.publish()
	}
	players := w.playerEntities()
	for _, e := range players {
		if e.warGuild == 0 || !a.view.Load().qualified(e.warGuild) {
			e.warGuild = 0
			w.returnHome(e)
		}
	}
	a.step(players)
	a.advanceOutpost(players, now, w.content != nil && len(w.content.Honor.Ranks) > 0)
	a.publish()
	for _, e := range players {
		if e.warGuild != 0 {
			w.sendWar(e, 0, "")
		}
	}
}
func (a *guildWar) finish(w *World) bool {
	a.publish()
	s := *a.view.Load()
	s.Result = "本场无人夺城"
	s.Now = time.Now().Unix()
	for _, row := range s.Scores {
		if row.Score <= 0 {
			break
		}
		if _, err := a.db.GetGuild(context.Background(), row.ID); err != nil {
			if !errors.Is(err, store.ErrGuildNotFound) {
				w.log.Error("guild war winner lookup", "err", err)
				return false
			}
			continue
		}
		lord := store.CastleLord{Day: a.start.Format("2006-01-02"), ID: row.ID, Name: row.Name}
		crown := a.db.CrownWithMVP
		if a.cfg.Slots > 0 {
			crown = a.db.CrownSiege
		}
		if err := crown(lord, a.cfg.Tax, a.mvp, a.mvpGold()); err != nil {
			w.log.Error("guild war settlement", "err", err)
			return false
		}
		last, err := a.db.LastLord()
		if err != nil {
			return false
		}
		a.lord = last
		s.Lord = last
		s.Result = "罗兰城主 · " + last.Name
		if a.mvp != 0 {
			s.Result += fmt.Sprintf("\nMVP %s · +%d 金币", a.hero[a.mvp], a.mvpGold())
		}
		break
	}
	a.publish()
	// Send before the handoff: a queued send on this world would run after removal.
	w.sendAll(proto.CmdS2CGuildWar, s)
	for _, world := range w.realm.allWorlds() {
		if world == w {
			continue
		}
		world.post(func(dst *World) {
			dst.sendAll(proto.CmdS2CGuildWar, s)
			for _, e := range dst.playerEntities() {
				dst.broadcastTitle(e)
			}
		})
	}
	for _, e := range w.playerEntities() {
		w.returnHome(e)
	}
	return true
}
