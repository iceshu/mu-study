package game

import (
	"encoding/json"
	"fmt"
	"os"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

type totemConfig struct {
	Costs       []int
	Exp, HP, MP int
}

func (c *Content) loadTotem(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var a totemConfig
	if err := readYAML(path, &a); err != nil {
		return err
	}
	if len(a.Costs) < 2 || len(a.Costs) > 5 || min(a.Exp, a.HP, a.MP) < 1 || a.Exp > 20 || max(a.HP, a.MP) > 100 {
		return fmt.Errorf("totem.yaml: expected 2..5 levels, exp 1..20 and hp/mp 1..100")
	}
	for _, cost := range a.Costs {
		if cost < 1 || cost > 999999 {
			return fmt.Errorf("totem.yaml: invalid gold cost %d", cost)
		}
	}
	c.Totem = a
	return nil
}

// Stable slots in achievement JSON and on the wire: XP, health, mana.
func (a totemConfig) steps() [3]int { return [3]int{a.Exp, a.HP, a.MP} }

func (w *World) totemAura(near []*Entity) (buff [3]int) {
	if w.content == nil || len(near) < 2 {
		return
	}
	a := w.content.Totem
	for _, e := range near {
		for i, step := range a.steps() {
			if lv := e.ach.Totems[i]; lv > 0 && lv <= len(a.Costs) {
				buff[i] = max(buff[i], step*lv)
			}
		}
	}
	return
}

type totemRequest struct {
	Action          string
	ID, Level, Cost int
}

func (w *World) raiseTotem(e *Entity, q totemRequest) string {
	if e.Dead || w.instance || w.trades[e.ID] != nil {
		return "请先复活、退出副本或结束交易"
	}
	costs := w.content.Totem.Costs
	i := q.ID - 1
	if i < 0 || i >= len(e.ach.Totems) {
		return msgBadPayload
	}
	lv := e.ach.Totems[i]
	if lv < 0 || lv >= len(costs) || lv != q.Level || costs[lv] != q.Cost {
		return "等级或价格已变化，请刷新"
	}
	if (lv == 0 && q.Action != "collect") || (lv > 0 && q.Action != "upgrade") {
		return msgBadPayload
	}
	if e.Gold < costs[lv] {
		return "金币不足"
	}
	next := *e
	next.Gold -= costs[lv]
	next.ach.Totems[i]++
	if err := w.persistBag(&next); err != nil {
		return "保存失败，请重试"
	}
	*e = next
	w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	return fmt.Sprintf("%s已升至 %d 级", [3]string{"苍鹰柱", "赤熊柱", "灵鹿柱"}[i], lv+1)
}

func (w *World) onTotem(s *net.Session, f proto.Frame) {
	var q totemRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil || w.content == nil {
			return
		}
		a := w.content.Totem
		if len(a.Costs) == 0 {
			w.send(e, proto.CmdS2CTotem, f.Seq, map[string]any{"msg": "图腾暂未开放"})
			return
		}
		msg := ""
		if q.Action != "info" {
			msg = w.raiseTotem(e, q)
		}
		w.send(e, proto.CmdS2CTotem, f.Seq, map[string]any{"levels": e.ach.Totems, "costs": a.Costs, "steps": a.steps(), "range": partyExpRange, "gold": e.Gold, "msg": msg})
	})
}
