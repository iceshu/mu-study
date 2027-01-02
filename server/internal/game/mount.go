package game

import (
	"encoding/json"
	"fmt"
	"os"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

// Mount IDs are permanent save bits and identify client model variants.
type Mount struct {
	Advance     AdvanceRule `json:"-"`
	ID          int         `json:"id"`
	Name        string      `json:"name"`
	Speed       int         `json:"speed"`
	Defense     int         `json:"defense"`
	Gate        string      `json:"gate"`
	Goal        int         `json:"goal"`
	Requirement string      `yaml:"-" json:"requirement"`
}

func (c *Content) loadMounts(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	if err := readYAML(path, &c.Mounts); err != nil {
		return err
	}
	if len(c.Mounts) != 4 {
		return fmt.Errorf("mounts.yaml: expected four tiers")
	}
	for i := range c.Mounts {
		m := &c.Mounts[i]
		m.Requirement = c.unlockRequirement(m.Gate, m.Goal)
		if !m.Advance.valid(c) || m.ID != i+1 || m.Name == "" || m.Speed != 10*m.ID || m.Defense < 1 || m.Defense > 10 || m.Goal < 1 || m.Requirement == "" {
			return fmt.Errorf("mounts.yaml: invalid tier %d", i+1)
		}
	}
	return nil
}
func (m Mount) owned(e *Entity) bool { return m.ID > 0 && e.mounts.Owned&(1<<(m.ID-1)) != 0 }
func (m Mount) eligible(e *Entity) bool {
	return meetsGate(e, m.Gate, m.Goal)
}
func (c *Content) unlockRequirement(gate string, goal int) string {
	switch gate {
	case "gold":
		return fmt.Sprintf("%d 金币", goal)
	case "tower":
		return fmt.Sprintf("万魔塔通关 %d 层", goal)
	case "rank":
		return fmt.Sprintf("竞技场胜后前 %d 名", goal)
	case "achievement":
		for _, a := range c.Achievements {
			if a.ID == goal {
				return "成就 · " + a.Name
			}
		}
	}
	return ""
}
func meetsGate(e *Entity, gate string, goal int) bool {
	switch gate {
	case "gold":
		return e.Gold >= goal
	case "tower":
		return e.tower.Best >= goal
	case "rank":
		return e.ach.Rank > 0 && e.ach.Rank <= goal
	case "achievement":
		return e.ach.Unlocked&(1<<(goal-1)) != 0
	}
	return false
}
func (w *World) equippedMount(e *Entity) Mount {
	if c := e.captured(e.mounts.ActiveCapture); c != nil {
		return Mount{ID: c.Skin, Speed: c.Speed, Defense: c.Defense, Name: c.Name}
	}
	id := e.mounts.Equipped
	if w.content != nil && id > 0 && id <= len(w.content.Mounts) {
		if m := w.content.Mounts[id-1]; m.owned(e) {
			return m.scaled(e)
		}
	}
	return Mount{}
}

// Never use request speed or a persisted riding flag. Dash is a separate mechanic.
func (e *Entity) walkSpeed() float64 {
	speed := e.rideSpeed()
	if speed > tilePerSec && e.rideEffort.sprint > 0 {
		return speed * 1.25
	}
	return speed
}
func (e *Entity) rideSpeed() float64 {
	if c := e.captured(e.mounts.ActiveCapture); c != nil && e.riding > 0 && c.Skin == e.riding {
		return tilePerSec * float64(100+c.Speed) / 100
	}
	if e.riding < 1 || e.riding > 4 || e.riding != e.mounts.Equipped || !(Mount{ID: e.riding}).owned(e) {
		return tilePerSec
	}
	return tilePerSec * float64(100+10*e.riding+e.mountStar(e.riding)) / 100
}
func (e *Entity) riderStar() int {
	if e.mounts.ActiveCapture != 0 {
		return 0
	}
	return e.mountStar(e.riding)
}
func (w *World) ride(e *Entity, id int) {
	if e.riding == id {
		return
	}
	if id == 0 {
		e.race = nil
		e.rideEffort.sprint = 0
	}
	e.riding = id
	w.syncRide(e)
}
func (w *World) syncRide(e *Entity) {
	e.Speed = e.walkSpeed()
	change := w.riderState(e)
	for _, other := range w.othersNear(e.X, e.Y, e.ID) {
		w.sendID(other, proto.CmdS2CRider, 0, change)
	}
	if path := remainingPath(e); len(path) >= 2 {
		w.broadcastAt(e.X, e.Y, proto.CmdS2CEntityMove, proto.EntityMove{EntityID: e.ID, Path: toProtoPath(path), Speed: e.Speed})
	}
}
func (w *World) riderState(e *Entity) map[string]any {
	return map[string]any{"id": e.ID, "mount": e.riding, "star": e.riderStar(), "mountTint": w.mountTint(e)}
}

func (w *World) dismount(e *Entity) {
	if e.riding != 0 {
		w.ride(e, 0)
		w.sendMounts(e, 0, "")
	}
}
func (w *World) mountAction(e *Entity, action string, id, fee int) string {
	if action == "info" {
		return ""
	}
	if action == "dismiss" {
		w.ride(e, 0)
		return ""
	}
	if e.Dead || e.HP <= 0 || w.trades[e.ID] != nil {
		return "当前状态不可操作"
	}
	if action == "sprint" || action == "jump" {
		return w.rideMove(e, action, time.Now())
	}
	if action == "skin_unlock" || action == "skin_equip" {
		return w.skinAction(e, action, id, fee)
	}
	if action == "advance" || action == "wings" {
		return w.advance(e, action == "wings", id, fee)
	}
	if id < 1 || id > len(w.content.Mounts) {
		return "无效坐骑"
	}
	m := w.content.Mounts[id-1]
	next := *e
	switch action {
	case "unlock":
		if m.owned(e) || !m.eligible(e) {
			return "已拥有或未满足条件"
		}
		if m.Gate == "gold" {
			if fee != m.Goal {
				return "价格已更新"
			}
			next.Gold -= m.Goal
		}
		next.mounts.Owned |= 1 << (id - 1)
		w.recompute(&next, false)
	case "equip":
		if !m.owned(e) {
			return "尚未解锁"
		}
		if id == e.mounts.Equipped {
			return ""
		}
		next.mounts.ActiveCapture = 0
		next.mounts.Equipped = id
		w.recompute(&next, false)
	case "summon":
		if w.equippedMount(e).ID != id {
			return "请先装备"
		}
		if w.instance || w.dungeon != nil || e.PKMode || time.Since(e.LastCombatAt) < 4*time.Second {
			return "战斗、PK 或副本中无法召唤"
		}
		w.ride(e, id)
		return ""
	default:
		return "无效操作"
	}
	if err := w.persistBag(&next); err != nil {
		return "保存失败，请重试"
	}
	*e = next
	if action == "equip" {
		w.ride(e, 0)
	}
	w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
	w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	return ""
}
func (w *World) onMount(s *net.Session, f proto.Frame) {
	var q struct {
		Action, Name string
		ID, Fee      int
	}
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		if e := w.playerOf(s); e != nil && w.content != nil {
			var msg string
			switch q.Action {
			case "race_start":
				msg = w.startRace(e, time.Now())
			case "race_cancel":
				e.race = nil
			case "capture", "rename", "release", "saddle":
				msg = w.tameAction(e, q.Action, q.ID, q.Name, time.Now())
			default:
				msg = w.mountAction(e, q.Action, q.ID, q.Fee)
			}
			w.sendMounts(e, f.Seq, msg)
		}
	})
}
func (w *World) sendMounts(e *Entity, seq uint32, msg string) {
	if w.content == nil || len(w.content.Mounts) == 0 {
		return
	}
	w.send(e, proto.CmdS2CMountState, seq, w.mountState(e, msg))
}

func (w *World) mountState(e *Entity, msg string) map[string]any {
	type row struct {
		Mount
		Star   int           `json:"star"`
		Recipe *advanceQuote `json:"recipe,omitempty"`
		Owned  bool          `json:"owned"`
		Ready  bool          `json:"ready"`
	}
	rows := make([]row, 0, 4)
	for _, m := range w.content.Mounts {
		star := e.mountStar(m.ID)
		r := row{Mount: m.scaled(e), Star: star, Owned: m.owned(e), Ready: m.eligible(e)}
		if star < maxStar {
			q := w.quote(e, m.Advance, star, e.mounts.Failures[m.ID-1])
			r.Recipe = &q
		}
		rows = append(rows, r)
	}
	return map[string]any{
		"stamina": mountCapacity - e.rideEffort.spent, "sprinting": e.rideEffort.sprint > 0,
		"growth": e.mountGrowth(),
		"skins":  w.skinRows(e), "dye": e.mounts.Dye, "skinDefense": w.skinDefense(e), "mountTint": w.mountTint(e),
		"race": w.raceState(e, time.Now()), "rows": rows, "stable": w.stableState(e), "star": e.riderStar(), "gold": e.Gold, "wings": w.wingState(e), "equipped": w.equippedMount(e).ID, "mount": e.riding, "speed": e.walkSpeed(), "msg": msg}
}
