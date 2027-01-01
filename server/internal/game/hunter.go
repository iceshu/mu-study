package game

import (
	"encoding/json"
	"fmt"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type hunterHunt struct {
	Goal   int `json:"goal"`
	Tokens int `json:"tokens"`
	Points int `json:"points"`
}
type hunterOffer struct {
	ID    int    `json:"id"`
	Tier  int    `json:"tier"`
	Cost  int    `json:"cost"`
	Limit int    `json:"limit"`
	Name  string `json:"name"`
	Rank  string `json:"rank"`
}
type HunterConfig struct {
	Hunts []hunterHunt
	Shop  []hunterOffer
}

func (c *Content) loadHunter(path string) error {
	var h HunterConfig
	if err := readYAML(path, &h); err != nil {
		return err
	}
	if len(h.Hunts) != 3 || len(h.Shop) != 3 {
		return fmt.Errorf("%s: expected three hunts and offers", path)
	}
	last := 0
	seen := map[int]bool{}
	for i, v := range h.Hunts {
		if v.Goal <= last || v.Goal > 999 || v.Tokens < 1 || v.Tokens > 999 || v.Points < 1 || v.Points > 999 {
			return fmt.Errorf("%s: invalid hunt %d", path, i)
		}
		last = v.Goal
	}
	for i, o := range h.Shop {
		item, ok := c.Items[o.ID]
		if !ok || !stacks(item) || seen[o.ID] || o.Tier < 0 || o.Tier >= len(c.Bounty.Ranks) || o.Cost < 1 || o.Cost > 999 || o.Limit < 1 || o.Limit > 99 {
			return fmt.Errorf("%s: invalid offer %d", path, i)
		}
		seen[o.ID] = true
		h.Shop[i].Name = item.Name
		h.Shop[i].Rank = c.Bounty.Ranks[o.Tier]
	}
	c.Hunter = h
	return nil
}

type hunterRequest struct {
	Action           string
	Week, ID, Bought int
}

func (e *Entity) resetHunter(now time.Time) {
	year, week := now.In(shanghai).ISOWeek()
	key := year*100 + week
	if e.hunter.Week != key {
		e.hunter = store.HunterProgress{Week: key, Tokens: e.hunter.Tokens}
	}
}
func (w *World) hunterState(e *Entity, msg string) map[string]any {
	p, h, b := e.hunter, w.content.Hunter, &w.content.Bounty
	tier := b.tier(e.bounty.Points)
	next := 0
	if tier+1 < len(b.Ranks) {
		next = (tier + 1) * b.Step
	}
	return map[string]any{"week": p.Week, "kills": p.Kills, "tokens": p.Tokens, "claimed": p.Claimed, "bought": p.Bought,
		"hunts": h.Hunts, "shop": h.Shop, "ranks": b.Ranks, "points": e.bounty.Points, "rank": b.Ranks[tier], "tier": tier, "next": next, "msg": msg}
}
func (w *World) hunterKill(e *Entity, now time.Time) {
	hunts := w.content.Hunter.Hunts
	if len(hunts) == 0 {
		return
	}
	e.resetHunter(now)
	if e.hunter.Kills >= hunts[len(hunts)-1].Goal {
		return
	}
	e.hunter.Kills++
	e.dirty = true
	w.send(e, proto.CmdS2CHunter, 0, w.hunterState(e, ""))
}
func (w *World) hunterAction(e *Entity, q hunterRequest, now time.Time) string {
	e.resetHunter(now)
	if q.Action == "info" {
		return ""
	}
	if q.Week != e.hunter.Week {
		return "新一周已开始，请重新选择"
	}
	if q.ID < 1 || q.ID > 3 {
		return msgBadPayload
	}
	i := q.ID - 1
	next := *e
	p := &next.hunter
	h, b := w.content.Hunter, &w.content.Bounty
	var msg string
	switch q.Action {
	case "claim":
		v := h.Hunts[i]
		if p.Claimed[i] || p.Kills < v.Goal {
			return "未完成或已领取"
		}
		p.Claimed[i] = true
		p.Tokens += v.Tokens
		next.bounty.Points += v.Points
		msg = fmt.Sprintf("猎印 +%d   声望 +%d", v.Tokens, v.Points)
	case "buy":
		o := h.Shop[i]
		if e.Dead || w.trades[e.ID] != nil {
			return "死亡或交易中无法兑换"
		}
		if p.Bought[i] != q.Bought || p.Bought[i] >= o.Limit {
			return "兑换次数已更新"
		}
		if b.tier(e.bounty.Points) < o.Tier || p.Tokens < o.Cost {
			return "猎人等级或猎印不足"
		}
		if !w.addItem(&next, Item{TplID: o.ID, Count: 1}) {
			return "背包空间不足"
		}
		p.Tokens -= o.Cost
		p.Bought[i]++
		msg = "已兑换 · " + o.Name
	default:
		return msgBadPayload
	}
	if w.persistBag(&next) != nil {
		return "保存失败，请重试"
	}
	*e = next
	if q.Action == "buy" {
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	} else {
		b.rotate(&e.bounty, now)
		w.send(e, proto.CmdS2CBounty, 0, b.state(e.bounty, msg))
	}
	return msg
}
func (w *World) onHunter(s *net.Session, f proto.Frame) {
	var q hunterRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil || w.content == nil || len(w.content.Hunter.Hunts) == 0 {
			return
		}
		msg := w.hunterAction(e, q, time.Now())
		w.send(e, proto.CmdS2CHunter, f.Seq, w.hunterState(e, msg))
	})
}
