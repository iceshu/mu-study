package game

import (
	"encoding/json"
	"fmt"
	"math/rand"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

// The roster and cursor are realm-owned. Ballots belong to this world and
// use entity IDs so a player transferring out cannot redeem an old offer.
type lootRoll struct {
	team  *party
	until time.Time
	votes map[int64]string
}

func (b *partyBook) setLoot(id int64, mode string) string {
	b.mu.Lock()
	defer b.mu.Unlock()
	p := b.byAccount[id]
	if p == nil || p.leader != id {
		return "只有队长可以设置分配"
	}
	switch mode {
	case "free", "round", "roll", "random", "hybrid":
	default:
		return "无效分配方式"
	}
	p.lootMode = mode
	b.push(p)
	return ""
}

func (w *World) onPartyLoot(s *net.Session, f proto.Frame) {
	var q struct {
		Mode, Choice string
		DropID       int64
	}
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil {
			return
		}
		var msg string
		if q.Mode != "" {
			msg = w.realm.parties.setLoot(e.AccountID, q.Mode)
		} else {
			msg = w.voteLoot(e, w.drops[q.DropID], q.Choice, time.Now())
		}
		if msg != "" {
			w.send(e, proto.CmdS2CPartyLoot, f.Seq, map[string]string{"msg": msg})
		}
	})
}

func (w *World) lootEligible(e *Entity, d *Drop) bool {
	return e != nil && e.Kind == "player" && !e.Dead && chebyshevXY(e.X, e.Y, d.X, d.Y) <= partyExpRange && w.canFit(e, d.TplID, d.Count)
}

func (w *World) sharePickup(e *Entity, d *Drop, now time.Time) bool {
	if d == nil || d.passed || d.TplID == 0 || e == nil || e.Dead || w.realm == nil || w.realm.parties == nil || chebyshevXY(e.X, e.Y, d.X, d.Y) > pickupRange+w.spriteBonus(e, 4)+w.reachBonus(d) {
		return false
	}
	if d.roll != nil {
		return true
	}
	b := w.realm.parties
	b.mu.Lock()
	p := b.byAccount[e.AccountID]
	if p == nil || p.lootMode == "" || p.lootMode == "free" {
		b.mu.Unlock()
		return false
	}
	nearby := map[int64]*Entity{}
	for _, m := range w.entities {
		if m.Kind == "player" && b.byAccount[m.AccountID] == p && w.lootEligible(m, d) {
			nearby[m.AccountID] = m
		}
	}
	if len(nearby) == 0 {
		b.mu.Unlock()
		return false
	}
	r := &lootRoll{team: p, until: now.Add(15 * time.Second), votes: map[int64]string{}}
	for _, m := range nearby {
		r.votes[m.ID] = ""
	}
	var winner *Entity
	// Hybrid reserves ballots for excellent, +7, jewels and wings.
	if p.lootMode == "random" {
		index := rand.Intn(len(nearby))
		for _, m := range nearby {
			if index == 0 {
				winner = m
				break
			}
			index--
		}
	} else if p.lootMode == "round" || len(nearby) == 1 || (p.lootMode == "hybrid" && w.reachBonus(d) < 2) {
		for i := range p.members {
			idx := (p.lootNext + i) % len(p.members)
			if m := nearby[p.members[idx].accountID]; m != nil {
				winner = m
				p.lootNext = (idx + 1) % len(p.members)
				break
			}
		}
	}
	b.mu.Unlock()
	d.roll = r
	if winner != nil {
		w.awardLoot(d, winner, "分配")
		return true
	}
	if release := r.until.Add(15 * time.Second); d.Expire.Before(release) {
		d.Expire = release
	}
	for _, m := range nearby {
		w.send(m, proto.CmdS2CPartyLoot, 0, map[string]any{"dropId": d.ID, "tplId": d.TplID, "count": d.Count, "level": d.Level, "seconds": 15})
	}
	return true
}

func (w *World) voteLoot(e *Entity, d *Drop, choice string, now time.Time) string {
	if d == nil || d.roll == nil || !now.Before(d.roll.until) {
		return "分配已结束"
	}
	if choice != "need" && choice != "greed" && choice != "pass" {
		return "无效选择"
	}
	r := d.roll
	if v, ok := r.votes[e.ID]; !ok || v != "" {
		return "不能重复参与分配"
	}
	r.votes[e.ID] = choice
	for _, v := range r.votes {
		if v == "" {
			return ""
		}
	}
	w.finishRoll(d)
	return ""
}

func (w *World) finishRoll(d *Drop) {
	r := d.roll
	b := w.realm.parties
	b.mu.Lock()
	pools := map[string][]*Entity{}
	for id, v := range r.votes {
		m := w.entities[id]
		if w.lootEligible(m, d) && b.byAccount[m.AccountID] == r.team {
			pools[v] = append(pools[v], m)
		}
	}
	b.mu.Unlock()
	for _, v := range []string{"need", "greed"} {
		if pool := pools[v]; len(pool) > 0 {
			w.awardLoot(d, pool[rand.Intn(len(pool))], map[string]string{"need": "需求", "greed": "贪婪"}[v])
			return
		}
	}
	w.awardLoot(d, nil, "")
}

func (w *World) awardLoot(d *Drop, winner *Entity, kind string) {
	r := d.roll
	d.roll = nil
	msg := "无人领取，转为自由拾取"
	if winner != nil {
		if ok, _, _, _, x, y := w.collectDrop(winner, d.ID, d); ok {
			winner.dirty = true
			w.send(winner, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(winner))
			w.broadcastAt(x, y, proto.CmdS2CDropDespawn, proto.DropDespawn{IDs: []int64{d.ID}})
			w.advanceGuide(winner, guidePickup)
			msg = fmt.Sprintf("%s · %s 获得 %s ×%d", kind, winner.Name, w.content.Items[d.TplID].Name, d.Count)
		}
	}
	d.passed = true
	for id := range r.votes {
		w.send(w.entities[id], proto.CmdS2CPartyLoot, 0, map[string]any{"closed": d.ID, "msg": msg})
	}
}
