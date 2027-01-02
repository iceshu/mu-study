package game

import (
	"context"
	"encoding/json"
	"fmt"
	"sort"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type ContestConfig struct {
	WorldBossDef     `yaml:",inline"`
	Windows          []string      `yaml:"windows"`
	Radius           int           `yaml:"radius"`
	RespawnSec       int           `yaml:"respawnSec"`
	PKPenalty        bool          `yaml:"pkPenalty"`
	HPPerPlayerPct   int           `yaml:"hpPerPlayerPct"`
	MaxPlayersScaled int           `yaml:"maxPlayersScaled"`
	MinDamage        int           `yaml:"minDamage"`
	LastHitGold      int           `yaml:"lastHitGold"`
	Rotation         []bossVariant `yaml:"rotation"`
	clock            TimedDef
}

func LoadBossContest(path string) (*ContestConfig, error) {
	var d ContestConfig
	if err := readYAML(path, &d); err != nil {
		return nil, err
	}
	if d.ID == "" || d.Name == "" || len(d.Windows) == 0 || d.Radius < 1 || d.RespawnSec < 1 ||
		d.HPPerPlayerPct < 1 || d.MaxPlayersScaled < 2 || d.MinDamage < 1 || d.LastHitGold < 1 || len(d.Rewards) == 0 {
		return nil, fmt.Errorf("invalid worldboss config")
	}
	d.clock = TimedDef{Kind: d.ID, Windows: d.Windows}
	if err := d.clock.parseWindows(); err != nil {
		return nil, err
	}
	last := 0
	for i, r := range d.Rewards {
		if (i == len(d.Rewards)-1 && r.Rank != 0) || (i < len(d.Rewards)-1 && r.Rank <= last) || r.Gold <= 0 || r.Exp != 0 {
			return nil, fmt.Errorf("invalid boss reward tier %d", i)
		}
		last = r.Rank
	}
	if err := d.validateRotation(); err != nil {
		return nil, err
	}
	return &d, nil
}

func (d *ContestConfig) window(now time.Time) (opening, next int64) {
	now = now.In(shanghai)
	row := d.clock.row(now)
	if row.EndMS != 0 {
		day := time.Date(now.Year(), now.Month(), now.Day(), 0, 0, 0, 0, shanghai)
		for _, p := range d.clock.periods {
			if day.Add(p.end).UnixMilli() == row.EndMS {
				opening = day.Add(p.start).UnixMilli()
				break
			}
		}
	}
	return opening, row.NextMS
}

type contender struct {
	ID      int64
	Name    string
	Damage  int
	GuildID int64
	Guild   string
}

type contestResult struct {
	Encounter *proto.BossSlot `json:",omitempty"`
	Players   []contender
	Guilds    []contender
	Killer    int64
	Champion  string
	MaxHP     int
	HP        int
}

// Only the spawn map mutates a run. Other maps see immutable bounded rows
// and a private lookup for their own sessions, never a mutable mob pointer.
type bossContest struct {
	cfg       *ContestConfig
	db        *store.SQLiteStore
	mob       *Entity
	encounter *proto.BossSlot
	base      int
	opening   int64
	nextTick  time.Time
	scores    map[int64]*contender
	champion  string
	pending   *contestResult
	dirty     bool
}
type contestSnapshot struct {
	board    proto.BossContest
	personal map[int64]proto.BossScore
}

func (d *ContestConfig) calendarRow(r *Realm, now time.Time, live bool) proto.BossRow {
	clock := d.clock.row(now.In(shanghai))
	row := d.scheduleRow(time.UnixMilli(clock.NextMS))
	row.Alive = live
	cal := &proto.BossCalendar{Windows: d.Windows, MinDamage: d.MinDamage, LastHitGold: d.LastHitGold, Fee: r.defs[d.Map].Fee}
	if live {
		cal.EndMS = clock.EndMS
	}
	for _, tier := range d.Rewards {
		prize := proto.BossPrize{Rank: tier.Rank, Gold: tier.Gold}
		for _, tpl := range tier.Items {
			prize.Items = append(prize.Items, r.content.Items[tpl].Name)
		}
		cal.Rewards = append(cal.Rewards, prize)
	}
	if len(d.Rotation) > 0 {
		start := clock.NextMS
		if live {
			start, _ = d.window(now)
		}
		for range 6 {
			cal.Rotation = append(cal.Rotation, d.slot(r, start))
			_, start = d.window(time.UnixMilli(start))
		}
		row.TplID, row.Name = cal.Rotation[0].TplID, cal.Rotation[0].Name
	}
	row.Calendar = cal
	return row
}

func (r *Realm) installContest(d *ContestConfig) error {
	w := r.World(d.Map)
	db, ok := r.mails.(*store.SQLiteStore)
	if !ok || db == nil || w == nil || w.instance || w.terrain == nil ||
		!w.terrain.IsWalkable(d.X, d.Y) || w.inSafeZone(d.X, d.Y) || r.content == nil || !r.content.Monsters[d.MonsterTpl].Boss {
		return fmt.Errorf("invalid contest storage, boss or spawn: %s", d.ID)
	}
	for _, v := range d.Rotation {
		if !r.content.Monsters[v.MonsterTpl].Boss {
			return fmt.Errorf("invalid rotation boss %d", v.MonsterTpl)
		}
		for _, tier := range v.Loot {
			if _, ok := r.content.Items[tier.Item]; !ok {
				return fmt.Errorf("unknown rotation item %d", tier.Item)
			}
		}
	}
	for _, rw := range d.Rewards {
		for _, tpl := range rw.Items {
			if _, ok := r.content.Items[tpl]; !ok {
				return fmt.Errorf("invalid contest reward item %d", tpl)
			}
		}
	}
	last, data, err := db.LastBossContest(d.ID)
	if err != nil {
		return err
	}
	c := &bossContest{cfg: d, db: db, opening: last}
	var result contestResult
	if data != nil {
		if err = json.Unmarshal(data, &result); err != nil {
			return err
		}
		c.champion = result.Champion
	}
	r.recordBoss(d.calendarRow(r, time.Now(), false), true)
	w.post(func(w *World) {
		w.contest = c
		if data != nil {
			c.publish(w, result)
		}
		c.tick(w, time.Now())
	})
	return nil
}

func (c *bossContest) tick(w *World, now time.Time) {
	if now.Before(c.nextTick) {
		return
	}
	c.nextTick = now.Add(time.Second)
	if c.pending != nil {
		c.commit(w)
		return
	}
	opening, _ := c.cfg.window(now)
	if c.mob != nil {
		if opening != c.opening {
			w.despawnMonsterQuiet(c.mob)
			c.finish(w, nil, now)
		} else if c.dirty {
			c.publish(w, c.result(nil))
			c.dirty = false
		}
		return
	}
	if opening == 0 || opening <= c.opening {
		return
	}
	d := c.cfg
	slot := d.slot(w.realm, opening)
	c.mob = w.spawnMonster(slot.TplID, d.X, d.Y, -1, 3)
	if c.mob == nil {
		return
	}
	c.encounter = &slot
	c.base = c.mob.MaxHP
	c.opening = opening
	c.scores = make(map[int64]*contender)
	w.realm.recordBoss(d.calendarRow(w.realm, now, true), false)
	c.publish(w, c.result(nil))
	w.announce(fmt.Sprintf("世界首领「%s」降临！坐标 (%d, %d)，争夺最强战盟！", slot.Name, d.X, d.Y), "event")
}

func (c *bossContest) inside(e *Entity) bool {
	if c == nil || c.mob == nil {
		return false
	}
	dx, dy := e.X-c.cfg.X, e.Y-c.cfg.Y
	return dx*dx+dy*dy <= c.cfg.Radius*c.cfg.Radius
}

// Bind guild on first hit. Re-entry, relog and switching guild cannot
// multiply scaling or move damage between guilds.
func (c *bossContest) hit(e *Entity, amount int) {
	if e.AccountID <= 0 {
		return
	}
	s := c.scores[e.AccountID]
	if s == nil {
		s = &contender{ID: e.AccountID, Name: e.Name}
		c.scores[s.ID] = s
		ctx := context.Background()
		if m, err := c.db.GetMember(ctx, s.ID); err == nil {
			if g, err := c.db.GetGuild(ctx, m.GuildID); err == nil {
				s.GuildID = g.ID
				s.Guild = g.Name
			}
		}
		n := min(len(c.scores), c.cfg.MaxPlayersScaled)
		hp := c.base + c.base*(n-1)*c.cfg.HPPerPlayerPct/100
		c.mob.HP += hp - c.mob.MaxHP
		c.mob.MaxHP = hp
	}
	s.Damage += min(amount, c.mob.HP)
	c.dirty = true
}

func sortedScores(scores map[int64]*contender) []contender {
	rows := make([]contender, 0, len(scores))
	for _, v := range scores {
		rows = append(rows, *v)
	}
	sort.Slice(rows, func(i, j int) bool {
		a, b := rows[i], rows[j]
		if a.Damage == b.Damage {
			return a.ID < b.ID
		}
		return a.Damage > b.Damage
	})
	return rows
}

func (c *bossContest) result(killer *Entity) contestResult {
	res := contestResult{Encounter: c.encounter, Players: sortedScores(c.scores), Champion: c.champion, MaxHP: c.mob.MaxHP, HP: c.mob.HP}
	guilds := map[int64]*contender{}
	for _, s := range res.Players {
		if s.GuildID != 0 {
			g := guilds[s.GuildID]
			if g == nil {
				g = &contender{ID: s.GuildID, Name: s.Guild}
				guilds[g.ID] = g
			}
			g.Damage += s.Damage
		}
	}
	res.Guilds = sortedScores(guilds)
	if killer != nil && killer.Kind == "player" {
		res.Killer = killer.AccountID
		if len(res.Guilds) > 0 {
			res.Champion = res.Guilds[0].Name
		}
	}
	return res
}

func (c *bossContest) publish(w *World, res contestResult) {
	snap := &contestSnapshot{personal: map[int64]proto.BossScore{}}
	b := &snap.board
	*b = proto.BossContest{
		Encounter: res.Encounter, ID: "world:" + c.cfg.ID, Live: c.mob != nil, HP: res.HP, MaxHP: res.MaxHP,
		MinDamage: c.cfg.MinDamage, Champion: res.Champion,
		Players: []proto.BossScore{}, Guilds: []proto.BossScore{},
	}
	for i, s := range res.Players {
		row := proto.BossScore{Name: s.Name, Damage: s.Damage, Rank: i + 1}
		snap.personal[s.ID] = row
		if i < 10 {
			b.Players = append(b.Players, row)
		}
		if s.ID == res.Killer {
			b.Killer = s.Name
		}
	}
	for i, s := range res.Guilds {
		if i >= 10 {
			break
		}
		b.Guilds = append(b.Guilds, proto.BossScore{Name: s.Name, Damage: s.Damage, Rank: i + 1})
	}
	w.realm.contestBoard.Store(snap)
	for _, other := range w.realm.allWorlds() {
		other.post(func(v *World) {
			for _, id := range v.bySession {
				v.sendContest(v.entities[id])
			}
		})
	}
}

func (w *World) sendContest(e *Entity) {
	if s := w.realm.contestBoard.Load(); s != nil && e != nil {
		b := s.board
		b.Me = s.personal[e.AccountID]
		w.send(e, proto.CmdS2CBossContest, 0, b)
	}
}

func (c *bossContest) finish(w *World, killer *Entity, now time.Time) {
	res := c.result(killer)
	c.mob = nil
	c.pending = &res
	c.scores = nil
	w.realm.recordBoss(c.cfg.calendarRow(w.realm, now, false), false)
	c.publish(w, res)
	c.commit(w)
}

func (c *bossContest) commit(w *World) {
	res := c.pending
	data, err := json.Marshal(res)
	if err == nil {
		err = c.db.SettleBossContest(c.cfg.ID, c.opening, data, c.cfg.mails(*res))
	}
	if err != nil {
		w.log.Error("retrying contest settlement", "err", err)
		return
	}
	c.pending = nil
	c.champion = res.Champion
	text := "「" + res.Encounter.Name + "」已撤离，本轮未击败。"
	if res.Killer != 0 {
		text = fmt.Sprintf("「%s」已被击败，奖励已邮寄！", res.Encounter.Name)
		for _, p := range res.Players {
			if p.ID == res.Killer {
				text += " 最后一击：" + p.Name
			}
		}
		if len(res.Guilds) > 0 {
			text += "  屠魔战盟：" + res.Champion
		}
	}
	w.announce(text, "event")
}

func (d *ContestConfig) mails(res contestResult) []store.MailDraft {
	var out []store.MailDraft
	if res.Killer == 0 {
		return nil
	}
	name := d.Name
	var variant bossVariant
	if res.Encounter != nil {
		name = res.Encounter.Name
		variant = d.variant(res.Encounter.StartMS)
	}
	for i, s := range res.Players {
		gold := 0
		var atts []store.MailAttachment
		if s.Damage >= d.MinDamage {
			for _, tier := range d.Rewards {
				if tier.Rank == 0 || i+1 <= tier.Rank {
					gold = tier.Gold
					for _, tpl := range tier.Items {
						atts = append(atts, store.MailAttachment{TplID: tpl, Count: 1})
					}
					break
				}
			}
		}
		body := fmt.Sprintf("伤害 %d · 第 %d 名", s.Damage, i+1)
		if item := variant.drop(s.Damage); item != 0 {
			atts = append(atts, store.MailAttachment{TplID: item, Count: 1})
			body += " · 贡献档额外掉落"
		}
		if s.ID == res.Killer {
			gold += d.LastHitGold
			body += fmt.Sprintf(" · 最后一击 +%d 金币", d.LastHitGold)
		}
		if gold > 0 {
			atts = append(atts, store.MailAttachment{Gold: gold})
			out = append(out, store.MailDraft{AccountID: s.ID, Sender: "世界首领", Title: name + " · 争夺奖励", Body: body, Attachments: atts})
		}
	}
	return out
}
