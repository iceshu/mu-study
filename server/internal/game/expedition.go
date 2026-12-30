package game

import (
	"fmt"
	"time"

	"mirserver/internal/store"
)

const mercAgent = 5

type ExpeditionRoute struct {
	Name    string `json:"name"`
	Fee     int    `json:"fee"`
	Seconds int    `json:"seconds"`
	Gold    int    `json:"gold"`
	Essence int    `json:"essence"`
}

func (c *Content) loadExpedition(path string) error {
	var routes []ExpeditionRoute
	if err := readYAML(path, &routes); err != nil {
		return err
	}
	if len(routes) != len(store.Sprites{}.Expeditions) {
		return fmt.Errorf("expedition.yaml: expected three routes")
	}
	for i, r := range routes {
		if r.Name == "" || len([]rune(r.Name)) > 5 || r.Fee < 0 || r.Fee > 999999 || (i == 0) != (r.Fee == 0) || r.Seconds < 1 || r.Seconds > 86400 || r.Gold < 1 || r.Gold > 99999 || r.Essence < 1 || r.Essence > 99 {
			return fmt.Errorf("expedition.yaml: invalid route %d", i+1)
		}
	}
	c.Expedition = routes
	return nil
}

func (e *Entity) away(agent int) bool {
	for _, trip := range e.sprites.Expeditions {
		if trip.Agent == agent {
			return true
		}
	}
	return false
}

func (w *World) canDispatch(e *Entity, agent int, now time.Time) bool {
	if agent == mercAgent {
		return w.activeMerc(e, now) != 0
	}
	p := e.sprites.Pets
	return agent >= 1 && agent <= len(p.Levels) && p.Levels[agent-1] > 0 && p.Active != agent && !e.away(agent)
}

// The sprite transaction persists the whole copy, including rewards and the consumed ticket.
// ID selects the route; Level is its revision. For dispatch only, Fee carries the agent ID (no payment).
func (w *World) expeditionAction(e *Entity, q spriteRequest, now time.Time) string {
	if q.ID < 1 || q.ID > len(w.content.Expedition) {
		return "无效路线"
	}
	i := q.ID - 1
	r, t := w.content.Expedition[i], &e.sprites.Expeditions[i]
	if t.Serial != q.Level {
		return "派遣状态已更新"
	}
	locked := i > 0 && !t.Unlocked
	switch q.Action {
	case "unlock_trip":
		if !locked || q.Fee != r.Fee || e.Gold < r.Fee {
			return "已开放、价格变更或金币不足"
		}
		e.Gold -= r.Fee
		t.Unlocked = true
	case "dispatch":
		if locked || t.Agent != 0 || !w.canDispatch(e, q.Fee, now) {
			return "路线或伙伴不可用"
		}
		t.Agent = q.Fee
		t.Ready = now.Unix() + int64(r.Seconds)
		t.Seconds, t.Gold, t.Essence = r.Seconds, r.Gold, r.Essence
	case "claim_trip":
		if t.Agent == 0 || now.Unix() < t.Ready {
			return "远征尚未完成"
		}
		if e.sprites.Essence > essenceCap-t.Essence {
			return "精华已满，请先兑换"
		}
		e.Gold += t.Gold
		e.sprites.Essence += t.Essence
		*t = store.Expedition{Unlocked: t.Unlocked, Serial: t.Serial}
	default:
		return "无效操作"
	}
	t.Serial++
	return ""
}

func (w *World) expeditionState(e *Entity, now time.Time) any {
	available := make([]int, 0, mercAgent)
	for id := 1; id <= mercAgent; id++ {
		if w.canDispatch(e, id, now) {
			available = append(available, id)
		}
	}
	return map[string]any{"routes": w.content.Expedition, "trips": e.sprites.Expeditions, "available": available, "now": now.Unix(), "gold": e.Gold}
}
