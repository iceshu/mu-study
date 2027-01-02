package game

import (
	"context"
	"encoding/json"
	"fmt"
	"os"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type DungeonConfig struct {
	Mechanics                           *dungeonMechanics
	ChestGold                           []int `yaml:"chestGold"`
	MaxDepth                            int   `yaml:"maxDepth"`
	DepthHP                             int   `yaml:"depthHP"`
	DepthAttack                         int   `yaml:"depthAttack"`
	ChestGoldThreshold                  int   `yaml:"chestGoldThreshold"`
	ChestSilverThreshold                int   `yaml:"chestSilverThreshold"`
	ChestMythicThreshold                int   `yaml:"chestMythicThreshold"`
	Free, Fee, Seconds, Gold, Exp, Item int
	HPMember                            int `yaml:"hpMember"`
	HPLevel                             int `yaml:"hpLevel"`
	AttackMember                        int `yaml:"attackMember"`
	AttackLevel                         int `yaml:"attackLevel"`
	Waves                               []struct{ Mob, Count int }
}

func (c *Content) loadDungeon(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	d := &c.Dungeon
	if err := readYAML(path, d); err != nil {
		return err
	}
	if d.Free < 0 || d.Fee <= 0 || d.Seconds < 1 || d.Seconds > 3600 ||
		d.Gold < 1 || d.Exp < 1 || c.Items[d.Item].Name == "" || len(d.Waves) < 2 || len(d.Waves) > 30 ||
		min(d.HPMember, d.HPLevel, d.AttackMember, d.AttackLevel, d.DepthHP, d.DepthAttack) < 0 || d.MaxDepth < 0 || d.MaxDepth > 100 || d.ChestGoldThreshold < 0 || d.ChestSilverThreshold < 0 || d.ChestMythicThreshold < 0 {
		return fmt.Errorf("party_dungeon.yaml: invalid settings")
	}
	if d.MaxDepth > 0 {
		if d.DepthHP < 1 || d.DepthAttack < 1 || max(d.DepthHP, d.DepthAttack) > 100 ||
			d.ChestSilverThreshold < 1 || d.ChestSilverThreshold >= d.ChestGoldThreshold ||
			d.ChestGoldThreshold >= d.ChestMythicThreshold || d.ChestMythicThreshold > d.Seconds || len(d.ChestGold) != 4 {
			return fmt.Errorf("party_dungeon.yaml: invalid mythic settings")
		}
		prev := 0
		for _, gold := range d.ChestGold {
			if gold <= prev || gold > 100000 {
				return fmt.Errorf("party_dungeon.yaml: invalid chest gold")
			}
			prev = gold
		}
	}
	for i, v := range d.Waves {
		m := c.Monsters[v.Mob]
		final := i == len(d.Waves)-1
		if !monsterFights(m) || m.Boss != final || v.Count < 1 || v.Count > 12 || final && v.Count != 1 {
			return fmt.Errorf("party_dungeon.yaml: invalid wave %d", i+1)
		}
	}
	return d.Mechanics.validate(*d)
}

func (c DungeonConfig) chest(s *proto.DungeonState, remaining int) {
	if s.Depth <= 0 || len(c.ChestGold) != 4 {
		return
	}
	i := 0
	for _, threshold := range []int{c.ChestSilverThreshold, c.ChestGoldThreshold, c.ChestMythicThreshold} {
		if remaining >= threshold {
			i++
		}
	}
	s.ChestTier = [...]string{"bronze", "silver", "gold", "mythic"}[i]
	s.ChestGold = c.ChestGold[i] * s.Depth
	s.RewardPreview = fmt.Sprintf("%s宝箱 · 金币 +%d", [...]string{"青铜", "白银", "黄金", "神话"}[i], s.ChestGold)
}

func (c DungeonConfig) charges(day string, balance int, now time.Time) int {
	if day != dailyDate(now) {
		return c.MaxDepth
	}
	return balance
}

func (c DungeonConfig) price(day string, used int, now time.Time) (int, int) {
	if day != dailyDate(now) {
		used = 0
	}
	if used < c.Free {
		return c.Free - used, 0
	}
	return 0, c.Fee
}

// Protected by partyBook.mu. Confirmation binds a price to a single invitation.
type dungeonCheck struct {
	couple bool
	raid   bool
	id     int64
	until  time.Time
	origin string
	fees   map[int64]int
	depth  int
}

func (p *party) cancelCheck() {
	if p.check == nil {
		return
	}
	p.check = nil
	for _, m := range p.members {
		_ = m.sess.Send(proto.CmdS2CPartyDungeon, 0, proto.DungeonState{Phase: "closed"})
	}
}
func (p *party) lobby(c DungeonConfig, m partyMember, now time.Time, affix proto.Affix) proto.DungeonState {
	s := proto.DungeonState{Phase: "lobby", Affix: affix, Waves: len(c.Waves), Seconds: c.Seconds}
	s.Free, s.Fee = c.price(m.entryDay, m.entries, now)
	if p == nil || len(p.members) < 2 {
		s.Msg = "至少需要两名队员，单人请挑战万魔塔"
		return s
	}
	s.Leader = p.leader == m.accountID
	if p.check != nil {
		s.Phase = "check"
		s.Check = p.check.id
		s.CheckLeft = int((p.check.until.Sub(now) + time.Second - 1) / time.Second)
		_, s.Ready = p.check.fees[m.accountID]
		if m.mapID != p.check.origin {
			s.Msg = "请先前往队长所在地图：" + p.check.origin
		}
	}
	for _, v := range p.members {
		ready := false
		if p.check != nil {
			_, ready = p.check.fees[v.accountID]
		}
		s.Members = append(s.Members, proto.DungeonMember{Class: v.class, Name: v.name, Level: v.level, Leader: v.accountID == p.leader, Ready: ready})
	}
	return s
}
func (w *World) onDungeon(sess *net.Session, f proto.Frame) {
	var req proto.DungeonRequest
	if json.Unmarshal(f.Payload, &req) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(sess)
		if e == nil || w.content == nil {
			return
		}
		if req.Action == "season" {
			board := w.countSeasonBoard(store.RaidSeason, w.content.RaidSeason, e.AccountID, time.Now())
			w.send(e, proto.CmdS2CPartyDungeon, f.Seq, map[string]any{"season": board})
			return
		}
		if w.dungeon != nil {
			if w.dungeon.done {
				return
			}
			if c := w.dungeon.council; c != nil {
				now := time.Now()
				if c.vote(e.AccountID, req, now) {
					w.dungeon.nextPush = time.Time{}
				} else {
					w.pushDungeon(e, now)
				}
			} else if req.Action == "leave" {
				w.leaveDungeon(e)
			} else {
				w.pushDungeon(e, time.Now())
			}
			return
		}
		now := time.Now()
		team, msg := w.dungeonLobby(e, req, now)
		if len(team) > 0 {
			// The ready check only returns a team for an exact depth match.
			msg = w.launchChallenge(team, req.Raid, req.Couple, now, req.Depth, req.Action == "solo")
			if msg == "" {
				return
			}
		}
		if msg != "" {
			w.send(e, proto.CmdS2CPartyDungeon, f.Seq, proto.DungeonState{Phase: "error", Msg: msg})
		}
	})
}

// Only the origin world reads live entities. No storage or map handoff under the roster lock.
func (w *World) dungeonLobby(e *Entity, q proto.DungeonRequest, now time.Time) ([]*Entity, string) {
	c := w.content.Dungeon
	minimum := 2
	gate := ""
	r := w.content.TeamRaid
	var spouse int64
	if q.Couple {
		if q.Raid {
			return nil, "副本模式无效"
		}
		c = w.content.Couple.dungeon()
		if q.Action != "decline" {
			spouse, gate = w.coupleGate(e.AccountID, now)
		}
	}
	if q.Raid {
		c = r.dungeon()
		minimum = 4
		if q.Action != "decline" {
			gate = w.raidGate(e.AccountID, now)
		}
	}
	if len(c.Waves) == 0 || w.instance {
		return nil, "当前无法进入组队副本"
	}
	b := w.realm.parties
	b.mu.Lock()
	defer b.mu.Unlock()
	p := b.byAccount[e.AccountID]
	if p != nil && p.check != nil && !now.Before(p.check.until) {
		p.cancelCheck()
	}
	me := memberOf(e, w.mapID)
	if q.Action == "solo" {
		_, fee := c.price(me.entryDay, me.entries, now)
		if p != nil || q.Raid || q.Couple || q.Depth != 0 || q.Check != 0 {
			return nil, "请离队后单人挑战，不支持钥石"
		}
		if q.Fee != fee || e.Gold < fee || e.Dead || w.trades[e.ID] != nil {
			return nil, "请确认费用、金币及角色状态"
		}
		return []*Entity{e}, ""
	}
	if p != nil && p.check != nil && (p.check.raid != q.Raid || p.check.couple != q.Couple) {
		// The roster's reopen button always requests ordinary info. Show an
		// outstanding raid invitation, but never reinterpret a mutating action.
		if q.Action != "info" || q.Raid || q.Couple {
			return nil, "请先结束当前集结"
		}
		q.Raid, q.Couple = p.check.raid, p.check.couple
		if q.Couple {
			c = w.content.Couple.dungeon()
		} else {
			c = r.dungeon()
		}
	}
	if q.Couple && gate == "" && q.Action != "decline" && (p == nil || len(p.members) != 2 || spouse != 0 && b.byAccount[spouse] != p) {
		gate = "请与伴侣单独组成两人队伍"
	}
	state := func(m partyMember) proto.DungeonState {
		s := p.lobby(c, m, now, w.content.weeklyAffix(now))
		if !q.Raid && !q.Couple {
			s.Hazard, _ = dungeonHazard(s.Affix.Name)
			if p == nil {
				s.SoloSeconds = soloSeconds(c)
				s.Msg = "集结需要两人，也可独自发起单人挑战"
			}
			s.MaxDepth = c.MaxDepth
			s.Keystone = c.charges(m.entryDay, m.keystone, now)
			if p != nil && p.check != nil {
				s.Depth = p.check.depth
			} else if q.Action == "info" && s.Leader && q.Depth >= 0 && q.Depth <= c.MaxDepth {
				s.Depth = q.Depth
			}
			c.chest(&s, c.Seconds)
		}
		if q.Couple {
			s.Couple = true
			s.Boss = w.content.Monsters[w.content.Couple.Boss].Name
			s.Loot = fmt.Sprintf("亲密度 +%d", w.content.Couple.Intimacy)
			s.Free, s.Fee, s.Affix = 1, 0, proto.Affix{}
		}
		if q.Raid {
			s.Lockouts = w.raidLockoutState(e, now)
			s.Raid = true
			for i := range s.Members {
				s.Members[i].Role = raidRole(s.Members[i].Class)
			}
			s.Boss = w.content.Monsters[r.Mob].Name
			s.Loot = fmt.Sprintf("%s ×1  ·  %d 金币", w.content.Items[r.Item].Name, r.Gold)
			s.Affix = proto.Affix{}
			if p == nil || len(p.members) < 2 {
				s.Msg = "请先组队，至少 4 人出发"
			}
		}
		// Never use the leader's equipment for another member's invitation.
		if m.accountID == e.AccountID {
			w.dungeonScore(e, &s)
		} else if local := w.playerOf(m.sess); local != nil && local.AccountID == m.accountID {
			w.dungeonScore(local, &s)
		}
		return s
	}
	reply := func(msg string) ([]*Entity, string) {
		s := state(me)
		if gate != "" {
			s.Locked = true
			s.Msg = gate
		}
		if msg != "" {
			s.Msg = msg
		}
		w.send(e, proto.CmdS2CPartyDungeon, 0, s)
		return nil, ""
	}
	if q.Action == "info" || gate != "" || p == nil || len(p.members) < minimum {
		return reply("")
	}
	lead := p.leader == e.AccountID
	if q.Action == "open" && lead {
		if p.check != nil {
			return reply("已有集结，请先取消")
		}
		if q.Depth < 0 || q.Depth > c.MaxDepth {
			return reply("钥石层级无效")
		}
		if q.Depth > c.charges(me.entryDay, me.keystone, now) {
			return reply("钥石不足")
		}
		p.check = &dungeonCheck{couple: q.Couple, raid: q.Raid, depth: q.Depth, id: w.allocID(), until: now.Add(time.Minute), origin: w.mapID, fees: map[int64]int{}}
	} else {
		d := p.check
		if d == nil || q.Check != d.id {
			return reply("集结已过期，请重新发起")
		}
		if q.Action != "decline" && d.origin != w.mapID {
			return reply("请前往队长所在地图：" + d.origin)
		}
		if q.Action != "decline" && q.Depth != d.depth {
			return reply("请重新确认钥石层级")
		}
		switch {
		case q.Action == "decline" && lead:
			p.cancelCheck()
			return nil, ""
		case q.Action == "decline":
			delete(d.fees, e.AccountID)
		case q.Action == "confirm" && !lead:
			_, fee := c.price(me.entryDay, me.entries, now)
			if q.Fee != fee || e.Gold < fee || e.Dead || w.trades[e.ID] != nil {
				return reply("请确认费用、金币及角色状态")
			}
			if d.depth > c.charges(me.entryDay, me.keystone, now) {
				return reply("钥石不足")
			}
			d.fees[e.AccountID] = fee
		case q.Action == "start" && lead:
			var team []*Entity
			for _, m := range p.members {
				paid, ready := d.fees[m.accountID]
				if m.accountID == p.leader {
					paid = q.Fee
				} else if !ready {
					continue
				}
				v := w.playerOf(m.sess)
				if v == nil || v.AccountID != m.accountID || v.Dead || w.trades[v.ID] != nil {
					return reply(m.name + " 不在本地图或状态异常")
				}
				_, fee := c.price(v.dungeonUsage.Day, v.dungeonUsage.Used, now)
				if paid != fee || v.Gold < fee {
					return reply(m.name + " 金币不足或费用已变更")
				}
				if d.depth > c.charges(v.dungeonUsage.Day, v.dungeonUsage.Keystone, now) {
					return reply(m.name + " 钥石不足")
				}
				team = append(team, v)
			}
			if len(team) < minimum {
				return reply(fmt.Sprintf("至少需要 %d 人出发", minimum))
			}
			if q.Raid {
				if msg := validateRaid(team); msg != "" {
					return reply(msg)
				}
			}
			if !q.Raid && len(team) > 5 {
				return reply("普通副本最多 5 人")
			}
			p.cancelCheck()
			return team, ""
		default:
			return reply("无权执行此操作")
		}
	}
	for _, m := range p.members {
		_ = m.sess.Send(proto.CmdS2CPartyDungeon, 0, state(*m))
	}
	return nil, ""
}

func soloSeconds(c DungeonConfig) int { return max(1, c.Seconds*3/5) }

type dungeonRun struct {
	solo bool
	dungeonEvents
	depth                          int
	pulses                         int
	council                        *raidCouncil
	couple                         [2]int64
	raid                           *TeamRaidConfig
	affix                          proto.Affix
	cfg                            DungeonConfig
	size, average, wave, remaining int
	ends, nextPush                 time.Time
	seats                          map[int64]*Entity // nil while connected; detached character during disconnect
	done                           bool
}

func (d *dungeonRun) hasSeat(id int64) bool { _, ok := d.seats[id]; return ok && !d.done }
func (d *dungeonRun) scale(m MonsterTpl) MonsterTpl {
	hp := 100 + (d.size-1)*d.cfg.HPMember + (d.average-1)*d.cfg.HPLevel + d.depth*d.cfg.DepthHP
	atk := 100 + (d.size-1)*d.cfg.AttackMember + (d.average-1)*d.cfg.AttackLevel + d.depth*d.cfg.DepthAttack
	m.HP = m.HP * hp / 100
	if g := d.cfg.Mechanics; g != nil && d.wave == len(d.cfg.Waves)-1 {
		m.HP = m.HP * g.GuardHP / 100
	}
	m.Atk = m.Atk * atk / 100
	m.DamageMin = m.DamageMin * atk / 100
	m.DamageMax = m.DamageMax * atk / 100
	if d.raid != nil && d.wave > 0 {
		f := d.raid.Forms[d.wave-1]
		return (secretTier{HP: f.HP, Attack: f.Attack}).scale(m)
	}
	return m
}
func (w *World) launchDungeon(team []*Entity, raid bool, now time.Time) string {
	return w.launchDungeonMode(team, raid, false, now)
}
func (w *World) launchDungeonMode(team []*Entity, raid, couple bool, now time.Time) string {
	return w.launchDungeonDepth(team, raid, couple, now, 0)
}
func (w *World) launchDungeonDepth(team []*Entity, raid, couple bool, now time.Time, depth int) string {
	return w.launchChallenge(team, raid, couple, now, depth, false)
}
func (w *World) launchChallenge(team []*Entity, raid, couple bool, now time.Time, depth int, solo bool) string {
	r, c := w.realm, w.content.Dungeon
	if solo {
		if raid || couple || depth != 0 || len(team) != 1 || team[0] == nil || len(r.parties.members(team[0].AccountID)) != 0 {
			return "单人挑战条件不符"
		}
		c.Seconds = soloSeconds(c)
		c.Gold /= 2
		c.Exp /= 2
	}
	if depth < 0 || depth > c.MaxDepth {
		return "钥石层级无效"
	}
	if (raid || couple) && depth != 0 {
		return "该副本不支持钥石"
	}
	d := &dungeonRun{solo: solo, cfg: c, depth: depth, affix: w.content.weeklyAffix(now), size: len(team), seats: map[int64]*Entity{}}
	if couple {
		if raid || len(team) != 2 {
			return "夫妻副本仅限两人"
		}
		k, msg := w.coupleGate(team[0].AccountID, now)
		if msg != "" {
			return msg
		}
		if k != team[1].AccountID {
			return "请与伴侣组队"
		}
		d.couple = [2]int64{team[0].AccountID, k}
		c = w.content.Couple.dungeon()
		d.cfg, d.affix = c, proto.Affix{}
	}
	if raid {
		if msg := validateRaid(team); msg != "" {
			return msg
		}
		for _, e := range team {
			if msg := w.raidGate(e.AccountID, now); msg != "" {
				return e.Name + " · " + msg
			}
		}
		d.raid = &w.content.TeamRaid
		c = d.raid.dungeon()
		d.cfg = c
		d.affix = proto.Affix{}
	}
	if !solo && !raid && !couple && (len(team) < 2 || len(team) > 5) {
		return "普通副本需要 2–5 人"
	}
	for _, e := range team {
		if e == nil || e.AccountID <= 0 {
			return "无效队员"
		}
		if _, duplicate := d.seats[e.AccountID]; duplicate {
			return "队员重复"
		}
		d.average += e.Level
		d.seats[e.AccountID] = nil
	}
	d.average = max(1, d.average/d.size)
	// Origin-world commands are serialized. Reject a replay during handoff,
	// even before the destination has admitted the party.
	r.mu.Lock()
	for id := range d.seats {
		if r.dungeonSeats[id] != nil {
			r.mu.Unlock()
			return "队员已在副本中"
		}
	}
	r.mu.Unlock()
	if !r.npcUpdateMu.TryLock() {
		return "副本繁忙，请重试"
	}
	a, err := r.createInstanceLocked(kindDevilSquare, func(a *World) { a.dungeon = d; a.OnKill = dungeonKill })
	r.npcUpdateMu.Unlock()
	if err != nil {
		return "副本不可用"
	}
	if !raid && !couple {
		if msg := w.chargeDungeon(team, depth, now); msg != "" {
			r.DestroyInstance(a)
			return msg
		}
	}
	r.mu.Lock()
	for _, e := range team {
		r.dungeonSeats[e.AccountID] = a
	}
	r.mu.Unlock()
	for _, e := range team {
		if !w.transfer(e, a, 20, 7) {
			a.post(func(a *World) {
				// A reconnect can already be queued behind the failed handoff.
				for _, live := range a.playerEntities() {
					if live.AccountID == e.AccountID {
						return
					}
				}
				a.disconnectDungeon(e)
			})
		}
	}
	a.post(func(a *World) {
		d.ends = time.Now().Add(time.Duration(c.Seconds) * time.Second)
		a.OnTick = tickDungeon
		a.nextWave()
	})
	return ""
}

// Validate the entire roster before staging. Never compensate with fallible
// individual saves: publish live balances only after the batch commits.
func (w *World) chargeDungeon(team []*Entity, depth int, now time.Time) string {
	c := w.content.Dungeon
	fees := make([]int, len(team))
	for i, e := range team {
		u := e.dungeonUsage
		_, fees[i] = c.price(u.Day, u.Used, now)
		if e.Gold < fees[i] {
			return e.Name + " 金币不足"
		}
		if c.charges(u.Day, u.Keystone, now) < depth {
			return e.Name + " 钥石不足"
		}
	}
	staged := make([]Entity, len(team))
	data := make([]store.PlayerData, len(team))
	for i, e := range team {
		v := *e
		if v.dungeonUsage.Day != dailyDate(now) {
			v.dungeonUsage = store.TowerProgress{Day: dailyDate(now), Keystone: c.MaxDepth}
		}
		v.dungeonUsage.Used++
		v.dungeonUsage.Keystone -= depth
		v.Gold -= fees[i]
		v.dirty = true
		w.gainPass(&v, now, "dungeon", 1)
		staged[i] = v
		if w.players != nil {
			data[i] = w.snapshotPlayer(&v)
		}
	}
	if w.players != nil {
		db, ok := w.players.(interface {
			SavePlayers(context.Context, []store.PlayerData) error
		})
		if !ok || db.SavePlayers(context.Background(), data) != nil {
			return "保存失败，请重试"
		}
	}
	for i, e := range team {
		*e = staged[i]
	}
	return ""
}

func (w *World) joinDungeon(e *Entity) {
	d := w.dungeon
	old := d.seats[e.AccountID]
	d.seats[e.AccountID] = nil
	if !d.ends.IsZero() {
		w.pushDungeon(e, time.Now())
	}
	if old != nil && old.Dead {
		w.killPlayer(e, nil, time.Now())
	}
}
func (w *World) disconnectDungeon(e *Entity) {
	e.sess = nil
	w.dungeon.seats[e.AccountID] = e
	w.realm.parties.report(e, w.mapID)
}
func (w *World) leaveDungeon(e *Entity) {
	if !w.dungeon.done && w.dungeon.isCouple() {
		w.endDungeon("一方退出，同心试炼结束")
		return
	}
	if !w.dungeon.done && w.dungeon.solo {
		w.endDungeon("已退出单人挑战")
		return
	}
	if !w.dungeon.done && w.dungeon.raid == nil {
		w.settleStreak(e, false, time.Now())
	}
	delete(w.dungeon.seats, e.AccountID)
	w.realm.mu.Lock()
	delete(w.realm.dungeonSeats, e.AccountID)
	w.realm.mu.Unlock()
	w.returnHome(e)
}
func (w *World) nextWave() {
	d := w.dungeon
	v := d.cfg.Waves[d.wave]
	d.wave++
	d.nextPush = time.Time{}
	for i := 0; i < v.Count; i++ {
		x, y := 18+i%4, 10+i/4
		if !w.IsWalkable(x, y) {
			x, y, _ = w.openTileIn(dsArena)
		}
		name := ""
		if d.cfg.Mechanics != nil && d.wave == len(d.cfg.Waves)-1 {
			name = d.stage(w, d.wave)
		}
		if d.raid != nil {
			name = w.content.Monsters[v.Mob].Name + " · " + d.raid.Forms[d.wave-1].Name
		}
		if w.spawnNamedMonster(v.Mob, x, y, -1, 2, name) != nil {
			d.remaining++
		}
	}
	if d.remaining == 0 {
		w.endDungeon("副本异常")
	}
}
func dungeonKill(w *World, mob, _ *Entity) {
	d := w.dungeon
	if d.done || d.remaining == 0 || mob.TplID != d.cfg.Waves[d.wave-1].Mob {
		return
	}
	d.remaining--
	d.nextPush = time.Time{}
}
func (w *World) pushDungeon(e *Entity, now time.Time) {
	d := w.dungeon
	s := proto.DungeonState{Phase: "run", Couple: d.isCouple(), Depth: d.depth, Affix: d.affix, Wave: d.wave, Waves: len(d.cfg.Waves), Remaining: d.remaining, Seconds: max(0, int(d.ends.Sub(now).Seconds()+0.999)), Dead: e.Dead}
	s.Solo = d.solo
	s.Hazard, _ = dungeonHazard(d.affix.Name)
	d.describe(w, &s, now)
	if d.depth > 0 {
		s.Seconds = max(0, int(d.ends.Sub(now)/time.Second))
		d.cfg.chest(&s, s.Seconds)
		s.Keystone = e.dungeonUsage.Keystone
	}
	if d.raid != nil && d.wave > 0 {
		s.Raid = true
		s.Form = d.raid.Forms[d.wave-1].Name
		if d.council != nil {
			s.Phase = "council"
			s.Loot = w.content.Items[d.raid.Item].Name + " ×1"
			d.council.describe(&s, e.AccountID, now)
		} else {
			s.EnrageIn, s.Enrage = d.rage(now)
		}
	}
	w.send(e, proto.CmdS2CPartyDungeon, 0, s)
}
func tickDungeon(w *World, now time.Time) {
	d := w.dungeon
	if d.done {
		return
	}
	if d.council != nil {
		if d.council.resolve(now) {
			w.endDungeon("")
		} else {
			w.broadcastDungeon(now, w.playerEntities())
		}
		return
	}
	if !now.Before(d.ends) {
		w.endDungeon("挑战超时")
		return
	}
	players := w.playerEntities()
	w.tickTraps(now, players)
	if d.raid != nil && d.remaining > 0 {
		w.pulseRaid(players, now)
	}
	alive := false
	for _, e := range players {
		alive = alive || !e.Dead
	}
	// A disconnected team can rejoin until timeout. A connected team with
	// only spectators left has wiped, even if a living member logged out.
	if len(players) == 0 {
		for _, e := range d.seats {
			alive = alive || e != nil && !e.Dead
		}
	}
	if !alive {
		w.endDungeon("队伍覆灭")
		return
	}
	if !d.spawnAt.IsZero() {
		if !now.Before(d.spawnAt) {
			d.spawnAt = time.Time{}
			w.nextWave()
		}
	} else if d.remaining == 0 {
		d.traps = nil
		d.strikeAt = time.Time{}
		for _, e := range players {
			if e.Dead {
				w.revivePlayer(e)
			}
		}
		for _, e := range d.seats {
			if e != nil && e.Dead {
				e.Dead = false
				e.HP = e.MaxHP
				e.MP = e.MaxMP
				w.savePlayer(e)
			}
		}
		if d.wave == len(d.cfg.Waves) {
			if d.raid != nil {
				w.openCouncil(players, now)
				w.broadcastDungeon(now, players)
				return
			}
			d.elapsed, d.rating = d.rate(now)
			if !d.solo {
				w.recordDungeonSpeed(now)
			}
			w.endDungeon("")
			return
		}
		if m := d.cfg.Mechanics; m != nil {
			d.spawnAt = now.Add(time.Duration(m.WaveWarning) * time.Second)
			d.nextPush = time.Time{}
		} else {
			w.nextWave()
		}
	}
	w.broadcastDungeon(now, players)
}
func (w *World) broadcastDungeon(now time.Time, players []*Entity) {
	d := w.dungeon
	if !d.done && !now.Before(d.nextPush) {
		for _, e := range players {
			w.pushDungeon(e, now)
		}
		d.nextPush = now.Add(time.Second)
	}
}
func (w *World) endDungeon(reason string) {
	d := w.dungeon
	if d.done {
		return
	}
	d.done = true
	c := d.cfg
	c.Gold, c.Exp = affixRewards(c.Gold, c.Exp, d.affix)
	msg := reason
	result := proto.DungeonState{Solo: d.solo, Phase: "result", Depth: d.depth, Affix: d.affix, Grade: d.rating.Grade, Bonus: d.rating.Gold, Elapsed: d.elapsed}
	if reason == "" && d.raid == nil && !d.isCouple() {
		result.Seconds = max(0, c.Seconds-d.elapsed)
		c.chest(&result, result.Seconds)
		c.Gold += d.rating.Gold + result.ChestGold
		msg = fmt.Sprintf("通关 · 经验 +%d · 金币 +%d · %s ×1", c.Exp, c.Gold, w.content.Items[c.Item].Name)
	}
	now := time.Now()
	if d.isCouple() && reason == "" {
		msg = w.coupleReward(now)
	}
	regroup := reason == "队伍覆灭" || reason == "挑战超时"
	settle := func(e *Entity) {
		if d.isCouple() {
			w.savePlayer(e)
			w.send(e, proto.CmdS2CPartyDungeon, 0, proto.DungeonState{Phase: "result", Regroup: regroup, Couple: true, Msg: msg})
			return
		}
		if d.raid != nil {
			text := reason
			if reason == "" {
				clear := now
				if d.council != nil {
					clear = d.council.clear
				}
				// The final form is the server-confirmed boss clear. The
				// weekly per-boss record is written before rewards are sent.
				boss := w.content.Monsters[d.raid.Mob].Name
				w.raidBossClear(e, boss, clear)
				text = w.raidReward(e, clear)
			}
			w.savePlayer(e)
			s := proto.DungeonState{Phase: "result", Regroup: regroup, Raid: true, Msg: text}
			if d.council != nil {
				d.council.describe(&s, e.AccountID, now)
			}
			w.send(e, proto.CmdS2CPartyDungeon, 0, s)
			return
		}
		if !d.solo && (reason == "" || reason == "挑战超时" || reason == "队伍覆灭") {
			w.settleStreak(e, reason == "", now)
		}
		if reason == "" {
			if d.solo {
				w.rewardNamed(e, c.Exp, c.Gold, []int{c.Item}, "单人挑战")
			} else {
				e.ach.Clears++
				w.circuitClear(e, "party", now)
				w.dailyAction(e, "event")
				w.rewardNamed(e, c.Exp, c.Gold, w.rollGem([]int{c.Item}, w.content.Gems.Dungeon), "组队副本")
			}
		}
		if reason == "" || e.dirty {
			w.savePlayer(e)
		}
		result.Regroup, result.Msg, result.Keystone = regroup && !d.solo, msg, e.dungeonUsage.Keystone
		w.send(e, proto.CmdS2CPartyDungeon, 0, result)
	}
	for _, e := range w.playerEntities() {
		settle(e)
	}
	for id, e := range d.seats {
		if e != nil {
			settle(e)
			w.realm.parties.leave(id)
		}
	}
	w.realm.mu.Lock()
	for id := range d.seats {
		delete(w.realm.dungeonSeats, id)
	}
	w.realm.mu.Unlock()
	w.realm.DestroyInstance(w)
}
