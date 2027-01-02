package game

import (
	"encoding/json"
	"fmt"
	"os"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

const escortCart = -38

type EscortConfig struct {
	NPC, X, Y, Bandit, HP, Damage, Radius, Seconds, Cap, Fee, Gold, Exp int
	Waves                                                               []int
}

func (c *Content) loadEscort(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) && c.Items[tplTreasure].Name == "" {
		return nil
	}
	s := &c.Escort
	if err := readYAML(path, s); err != nil {
		return err
	}
	m := c.Monsters[s.Bandit]
	if s.NPC != 3 || c.NPCs[s.NPC].Map != "lorencia" || !monsterFights(m) || m.Static || m.Boss ||
		min(s.HP, s.Damage, s.Radius, s.Seconds, s.Cap, s.Fee, s.Gold, s.Exp) < 1 ||
		max(s.HP, s.Damage, s.Gold, s.Exp, s.Fee) > 1000000 || s.Radius > 12 || s.Cap > 20 ||
		s.Seconds > 1800 || len(s.Waves) < 2 || len(s.Waves) > 10 {
		return fmt.Errorf("escort.yaml: invalid route, combat or economy")
	}
	last := 0
	for _, i := range s.Waves {
		if i <= last {
			return fmt.Errorf("escort.yaml: waves must increase")
		}
		last = i
	}
	return nil
}

type escortRun struct {
	cart             *Entity
	path             []Point
	step, wave, tier int
	raiders          []int64
	helpers          map[int64]bool
	next, end        time.Time
}

func escortDay(e *Entity, now time.Time) {
	a := &e.ach
	if day := dailyDate(now); a.EscortDay != day {
		a.EscortDay = day
		a.EscortUsed = 0
		a.EscortShares = 0
		a.EscortTier = 1
	}
}

func (w *World) escortAction(e *Entity, action string, now time.Time) string {
	if action == "info" {
		return ""
	}
	if action != "accept" && action != "refresh" {
		return msgBadPayload
	}
	s := w.content.Escort
	n, ok := w.content.LookupNPC(s.NPC)
	if !ok || w.instance || w.mapID != n.Map || e.Dead || petrified(e, now) || w.trades[e.ID] != nil || chebyshevXY(e.X, e.Y, n.X, n.Y) > talkRange {
		return "请到勇者大陆酒吧老板身旁接镖"
	}
	if w.escorts[e.ID] != nil {
		return "已有镖车在途"
	}
	next := *e
	escortDay(&next, now)
	a := &next.ach
	if a.EscortUsed >= s.Cap {
		return "今日押镖次数已用完"
	}
	if action == "refresh" {
		if a.EscortTier >= 3 {
			return "已是最高品质"
		}
		if next.Gold < s.Fee {
			return "金币不足"
		}
		next.Gold -= s.Fee
		a.EscortTier++
		if w.persistBag(&next) != nil {
			return "保存失败，请重试"
		}
		*e = next
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		return ""
	}
	path, ok := w.terrain.FindPath(n.X, n.Y, s.X, s.Y)
	if !ok || s.Waves[len(s.Waves)-1] >= len(path)-1 {
		return "镖路不通"
	}
	for _, i := range s.Waves {
		if w.inSafeZone(path[i].X, path[i].Y) {
			return "伏击点不可用"
		}
	}
	tier := a.EscortTier
	a.EscortUsed++
	a.EscortTier = 1
	if w.persistBag(&next) != nil {
		return "保存失败，请重试"
	}
	*e = next
	cart := w.addNPC(NpcTpl{ID: escortCart, Name: e.Name + "的镖车", X: n.X, Y: n.Y})
	cart.HP, cart.MaxHP, cart.Speed = s.HP, s.HP, 2
	w.broadcastSpawn(cart)
	r := &escortRun{cart: cart, path: path, tier: tier, next: now.Add(time.Second), end: now.Add(time.Duration(s.Seconds) * time.Second), helpers: map[int64]bool{}}
	if w.realm != nil && w.realm.parties != nil {
		for _, p := range w.entities {
			if p != e && p.Kind == "player" && !p.Dead && chebyshevXY(p.X, p.Y, n.X, n.Y) <= s.Radius && w.realm.parties.sameParty(e.AccountID, p.AccountID) {
				r.helpers[p.ID] = true
			}
		}
	}
	if w.escorts == nil {
		w.escorts = map[int64]*escortRun{}
	}
	w.escorts[e.ID] = r
	return ""
}

// Resolve one tile at a time through standard AOI movement. A live wave
// pins the cart even when the driver is away; leaving cannot freeze damage.
func (w *World) tickEscorts(now time.Time) {
	for id, r := range w.escorts {
		if now.Before(r.next) {
			continue
		}
		r.next = now.Add(time.Second)
		e, c, s := w.entities[id], r.cart, w.content.Escort
		if !now.Before(r.end) {
			w.finishEscort(e, r, now, "押镖超时")
			continue
		}
		if c.PathIdx < len(c.Path) {
			continue
		}
		for helper := range r.helpers {
			p := w.entities[helper]
			if p == nil || p.Dead || chebyshevXY(p.X, p.Y, c.X, c.Y) > s.Radius || !w.realm.parties.sameParty(e.AccountID, p.AccountID) {
				delete(r.helpers, helper)
			}
		}
		if r.wave < len(s.Waves) && r.step == s.Waves[r.wave] {
			r.wave++
			for _, dx := range []int{-1, 1, 0}[:min(3, r.wave+1)] {
				x := c.X + dx
				if !w.IsWalkable(x, c.Y) || w.inSafeZone(x, c.Y) {
					x = c.X
				}
				m := w.spawnNamedMonster(s.Bandit, x, c.Y, -1, 0, "蛮牛劫匪")
				m.escortRaider = true
				r.raiders = append(r.raiders, m.ID)
			}
		} else {
			live := r.raiders[:0]
			for _, mid := range r.raiders {
				if m := w.entities[mid]; m != nil && !m.Dead {
					live = append(live, mid)
					damage := min(c.HP, s.Damage)
					c.HP -= damage
					w.broadcastDamage(m, c, 0, damage, false, false, false)
				}
			}
			r.raiders = live
		}
		if c.HP == 0 {
			w.finishEscort(e, r, now, "镖车被毁，押镖失败")
			continue
		}
		msg := ""
		if len(r.raiders) == 0 && !e.Dead && chebyshevXY(e.X, e.Y, c.X, c.Y) <= s.Radius {
			if r.step == len(r.path)-1 {
				if w.trades[id] != nil {
					msg = "请结束交易领取奖励"
				} else if reward, ok := w.escortReward(e, r, now, false); ok {
					for hid := range r.helpers {
						p := w.entities[hid]
						if w.realm.parties.sameParty(e.AccountID, p.AccountID) {
							text, _ := w.escortReward(p, r, now, true)
							w.sendEscort(p, 0, now, "协护 · "+text, true)
						}
					}
					w.finishEscort(e, r, now, "送达 · "+reward)
					continue
				} else {
					msg = reward
				}
			} else {
				w.setMovePath(c, r.path[r.step:r.step+2])
				r.step++
			}
		}
		w.sendEscort(e, 0, now, msg, false)
	}
}

func (w *World) escortReward(e *Entity, r *escortRun, now time.Time, share bool) (string, bool) {
	s := w.content.Escort
	next := *e
	escortDay(&next, now)
	divisor := 1
	if share {
		if next.ach.EscortShares >= s.Cap {
			return "今日协护奖励已满", false
		}
		if w.trades[e.ID] != nil {
			return "交易中，无法领奖", false
		}
		next.ach.EscortShares++
		divisor = 2
	}
	scaled := func(base int) int {
		return max(1, int(int64(base)*int64(r.tier)*int64(r.cart.HP)/int64(r.cart.MaxHP)/int64(divisor)))
	}
	gold, xp, gems := scaled(s.Gold), scaled(s.Exp), scaled(2)
	balance, ok := addGold(next.Gold, gold)
	if !ok {
		return "金币已达上限", false
	}
	if !w.addItem(&next, Item{TplID: tplBless, Count: gems}) {
		return msgBagFull, false
	}
	next.Gold = balance
	next.ach.Earned += gold
	leveled := w.applyExp(&next, xp)
	var err error
	var discovery string
	if share {
		err = w.persistBag(&next)
	} else {
		discovery = journalEvent(&next.ach.Journal, now, 0, r.tier, r.cart.HP*10 >= r.cart.MaxHP*9)
		err = w.persistCountSeason(&next, now, store.EscortSeason, w.content.EscortSeason)
	}
	if err != nil {
		return "保存失败，请重试", false
	}
	*e = next
	if !share {
		w.send(e, proto.CmdS2CJournal, 0, w.journalState(e.ach.Journal, discovery))
	}
	w.sendExpGain(e, leveled)
	w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	return fmt.Sprintf("金币 +%d  经验 +%d  祝福宝石 ×%d", gold, xp, gems), true
}

func (w *World) finishEscort(e *Entity, r *escortRun, now time.Time, msg string) {
	delete(w.escorts, e.ID)
	for _, id := range r.raiders {
		w.despawnMonsterQuiet(w.entities[id])
	}
	c := r.cart
	w.grid.Remove(c.ID)
	delete(w.entities, c.ID)
	for _, id := range w.grid.Neighbors9(c.X, c.Y) {
		w.sendID(id, proto.CmdS2CAOIDespawn, 0, proto.AOIDespawn{IDs: []int64{c.ID}})
	}
	w.sendEscort(e, 0, now, msg, true)
}

func (w *World) sendEscort(e *Entity, seq uint32, now time.Time, msg string, settled bool) {
	escortDay(e, now)
	s := w.content.Escort
	d := map[string]any{
		"tier": e.ach.EscortTier, "fee": s.Fee, "left": max(0, s.Cap-e.ach.EscortUsed),
		"gold": s.Gold, "exp": s.Exp, "radius": s.Radius, "destX": s.X, "destY": s.Y,
		"seconds": s.Seconds, "waves": len(s.Waves), "cap": s.Cap, "active": false, "msg": msg,
		"settled": settled,
	}
	if r := w.escorts[e.ID]; r != nil {
		c := r.cart
		d["active"], d["tier"], d["x"], d["y"], d["hp"], d["maxHp"] = true, r.tier, c.X, c.Y, c.HP, c.MaxHP
		d["step"], d["total"], d["wave"], d["enemies"], d["seconds"] = r.step, len(r.path)-1, r.wave, len(r.raiders), int(r.end.Sub(now).Seconds())
	} else {
		d["season"] = w.escortSeasonBoard(e.AccountID, now)
	}
	w.send(e, proto.CmdS2CEscort, seq, d)
}

func (w *World) onEscort(sess *net.Session, f proto.Frame) {
	var q struct{ Action string }
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		if e := w.playerOf(sess); e != nil && w.content != nil {
			now := time.Now()
			msg := w.escortAction(e, q.Action, now)
			w.sendEscort(e, f.Seq, now, msg, false)
		}
	})
}
