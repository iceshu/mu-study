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

type MercTier struct {
	Name   string `json:"name"`
	Hire   int    `json:"hire"`
	Wage   int    `json:"wage"`
	Revive int    `json:"revive"`
	Attack int    `json:"attack"`
}

func (c *Content) loadMerc(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	if err := readYAML(path, &c.Merc); err != nil {
		return err
	}
	if len(c.Merc) != 3 {
		return fmt.Errorf("merc.yaml: expected three tiers")
	}
	for i, m := range c.Merc {
		if m.Name == "" || m.Hire <= 0 || m.Wage <= 0 || m.Revive <= 0 || m.Attack <= 0 || m.Attack > 100000 {
			return fmt.Errorf("merc.yaml: invalid tier %d", i+1)
		}
	}
	return nil
}

func (w *World) activeMerc(e *Entity, now time.Time) int {
	m := e.merc
	if m.Tier < 1 || w.content == nil || m.Tier > len(w.content.Merc) || m.Fallen || e.away(mercAgent) || m.Paid != dailyDate(now) {
		return 0
	}
	return m.Tier
}

const mercMaxLevel = 20

func newMercContract(tier int) store.Mercenary {
	return store.Mercenary{Tier: tier, Level: 1, Loyalty: 50}
}

func levelMerc(m *store.Mercenary) {
	m.XP = 0
	m.Level++
	m.Loyalty = min(100, m.Loyalty+2)
}

func (w *World) mercAttack(m store.Mercenary) int {
	return w.content.Merc[m.Tier-1].Attack * (100 + 5*(m.Level-1) + m.Loyalty/5) / 100
}
func (w *World) mercState(e *Entity, now time.Time) any {
	if w.content == nil || len(w.content.Merc) == 0 {
		return nil
	}
	m := e.merc
	if m.Tier < 0 || m.Tier > len(w.content.Merc) {
		return nil
	}
	state := map[string]any{
		"rows": w.content.Merc, "contract": m, "active": w.activeMerc(e, now),
		"due": m.Tier > 0 && m.Paid != dailyDate(now), "attack": 0,
	}
	if m.Tier == 0 {
		preview := make([]int, len(w.content.Merc))
		for i := range preview {
			preview[i] = w.mercAttack(newMercContract(i + 1))
		}
		state["hireAttack"] = preview
	} else {
		state["away"] = e.away(mercAgent)
		state["attack"] = w.mercAttack(m)
		if m.Level < mercMaxLevel {
			levelMerc(&m) // Preview on a copy, including the loyalty gain.
			state["nextAttack"] = w.mercAttack(m)
		}
	}
	return state
}
func (w *World) mercAOI(e *Entity, now time.Time, target *Entity) {
	msg := map[string]any{"id": e.ID, "tier": w.activeMerc(e, now)}
	if target != nil {
		msg["x"] = target.X
		msg["y"] = target.Y
	}
	w.broadcastAt(e.X, e.Y, proto.CmdS2CMercAOI, msg)
}
func (w *World) tickMerc(now time.Time) {
	if w.content == nil || len(w.content.Merc) == 0 {
		return
	}
	day := dailyDate(now)
	if day == w.mercDay {
		return
	}
	w.mercDay = day
	for _, e := range w.entities {
		if e.Kind == "player" && e.merc.Tier > 0 && e.merc.Paid != day {
			w.mercAOI(e, now, nil)
			w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncAt(e, now))
		}
	}
}
func (w *World) mercAction(e *Entity, action string, tier, fee int, now time.Time) string {
	if w.content == nil || tier < 1 || tier > len(w.content.Merc) || e.Dead || e.HP <= 0 || w.trades[e.ID] != nil {
		return "当前无法操作"
	}
	row := w.content.Merc[tier-1]
	next := *e
	m := &next.merc
	day := dailyDate(now)
	if action != "hire" && m.Tier != tier {
		return "契约已变更"
	}
	cost := 0
	switch action {
	case "hire":
		if m.Tier != 0 {
			return "请先解雇当前佣兵"
		}
		*m = newMercContract(tier)
		m.Paid = day
		cost = row.Hire
	case "wage":
		if m.Paid == day {
			return "今日已结清"
		}
		m.Paid = day
		m.Loyalty = min(100, m.Loyalty+10)
		cost = row.Wage
	case "revive":
		if !m.Fallen {
			return "佣兵未阵亡"
		}
		m.Fallen = false
		cost = row.Revive
	case "dismiss":
		if e.away(mercAgent) {
			return "请先领取佣兵远征奖励"
		}
		*m = store.Mercenary{}
	default:
		return "无效操作"
	}
	if cost != fee {
		return "费用已变更"
	}
	if e.Gold < cost {
		return "金币不足"
	}
	next.Gold -= cost
	if err := w.persistBag(&next); err != nil {
		return "保存失败"
	}
	*e = next
	w.mercAOI(e, now, nil)
	return ""
}
func (w *World) onMerc(s *net.Session, f proto.Frame) {
	var q struct {
		Action    string
		Tier, Fee int
	}
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		if e := w.playerOf(s); e != nil {
			now := time.Now()
			msg := w.mercAction(e, q.Action, q.Tier, q.Fee, now)
			state := w.attrSyncAt(e, now)
			state.MercMsg = msg
			w.send(e, proto.CmdS2CAttrSync, f.Seq, state)
			if msg == "" {
				w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
			}
		}
	})
}
func (w *World) fallMerc(e *Entity, now time.Time) {
	if w.activeMerc(e, now) == 0 {
		return
	}
	e.merc.Fallen = true
	e.merc.Loyalty = max(0, e.merc.Loyalty-15)
	e.dirty = true
	w.mercAOI(e, now, nil)
}

// Combine the assist with a validated hit so loot, boss credit and death fire once.
func (w *World) mercAssist(e, target *Entity, now time.Time) int {
	if e.Kind != "player" || target.Kind != "monster" || target.wildSkin != 0 || now.Before(e.mercNext) || w.activeMerc(e, now) == 0 {
		return 0
	}
	e.mercNext = now.Add(2 * time.Second)
	m := &e.merc
	damage := w.mercAttack(*m)
	if m.Level < mercMaxLevel {
		m.XP++
		if m.XP >= 10 {
			levelMerc(m)
		}
		e.dirty = true
		w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncAt(e, now))
	}
	w.mercAOI(e, now, target)
	return damage
}
