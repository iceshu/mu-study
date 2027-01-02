package game

import (
	"fmt"
	"mirserver/internal/proto"
)

const focusEvery = 5
const focusChance = 20

func (w *World) lootState(e *Entity) *proto.LootState {
	if e == nil || w.content == nil || len(w.content.Sets) == 0 {
		return nil
	}
	a := &e.ach
	s := &proto.LootState{LootRules: proto.LootRules{Target: a.LootTarget, Filter: a.LootFilter, SkipPotions: a.SkipPotions}, Every: focusEvery, Chance: focusChance, Misses: make(map[int]int)}
	for id, n := range a.BossMisses {
		if n > 0 {
			s.Misses[id] = int(n)
		}
	}
	return s
}

// Only the five armor slots; never bypass wing crafting or special weapons.
func (w *World) focusArmor(id int) (ItemTpl, bool) {
	t, ok := w.itemTpl(id)
	if !ok || t.Type != "equip" || t.SetID <= 0 || w.content == nil {
		return ItemTpl{}, false
	}
	_, ok = w.content.Sets[t.SetID]
	switch t.Slot {
	case "helmet", "armor", "pants", "gloves", "boots":
		return t, ok
	}
	return ItemTpl{}, false
}

func (w *World) setLoot(e *Entity, q *proto.LootRules) proto.GearScoreResult {
	if e == nil || q == nil || q.Filter < 0 || q.Filter > 2 {
		return proto.GearScoreResult{Msg: msgBadPayload}
	}
	if _, ok := w.focusArmor(q.Target); q.Target != 0 && !ok {
		return proto.GearScoreResult{Msg: "仅可追踪套装防具"}
	}
	e.ach.LootTarget, e.ach.LootFilter, e.ach.SkipPotions = q.Target, q.Filter, q.SkipPotions
	e.dirty = true
	return proto.GearScoreResult{OK: true, Msg: "角色掉落规则已保存"}
}

// One personal roll per eligible kill, outside double-loot and party distribution.
func (w *World) focusKill(e *Entity, b MonsterTpl) bool {
	if e == nil || e.Kind != "player" || !b.Boss || b.Static || b.TplID <= 0 || b.TplID >= len(e.ach.BossMisses) || e.ach.LootTarget == 0 {
		return false
	}
	t, ok := w.focusArmor(e.ach.LootTarget)
	if !ok {
		return false
	}
	n := &e.ach.BossMisses[b.TplID]
	msg := ""
	switch {
	case int(*n) < focusEvery-1 && w.rollFloat() >= float64(focusChance)/100:
		*n++
		msg = fmt.Sprintf("%s · %s 定向进度 %d/%d", b.Name, t.Name, *n, focusEvery)
	case w.addItem(e, Item{TplID: t.TplID, Count: 1}):
		*n = 0
		msg = b.Name + " · 定向掉落「" + t.Name + "」已入包"
	default:
		*n = focusEvery - 1
		msg = "背包已满 · 下次击败" + b.Name + "必得定向防具"
	}
	e.dirty = true
	w.send(e, proto.CmdS2CSysNotice, 0, proto.SysNotice{Kind: "event", Text: msg})
	return true
}

// Automatic pickup only. Manual pickup remains an explicit override.
func (w *World) lootAllowed(e *Entity, d *Drop) bool {
	a := &e.ach
	if d.TplID == 0 || (a.LootFilter == 0 && !a.SkipPotions) {
		return true
	}
	t, _ := w.itemTpl(d.TplID)
	if t.Type == "hp" || t.Type == "mp" {
		return !a.SkipPotions
	}
	if t.Type != "equip" || t.Slot == "wings" || len(d.Exc) > 0 || d.Level >= 7 {
		return true
	}
	if target, ok := w.focusArmor(a.LootTarget); ok && target.SetID == t.SetID {
		return true
	}
	return a.LootFilter == 0 || a.LootFilter == 1 && (d.Level > 0 || d.Luck)
}
