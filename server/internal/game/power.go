package game

import (
	"maps"

	"mirserver/internal/proto"
)

// combatPower rates permanent, gear-inclusive stats, never remaining HP/MP.
// 50/level, 10/attack, 8/defense (both schools), 2/HP, 1/MP,
// 20/crit point, 30/excellent hit point (whole %). Gear premiums reward
// investment and utility not captured by raw stats: 15/+level, 60/excellent
// option and 300/wing generation. Display only; not a damage multiplier.
func (w *World) combatPower(e *Entity) int {
	g := e.Gear
	return 1000*e.Rebirth + 50*e.Level + 10*(e.Atk+e.Matk) + 8*(e.Def+e.Mdef) + 2*e.MaxHP + e.MaxMP +
		20*w.critRatePct(e) + 30*g.ExcRate + 15*g.EnhanceSum + 60*g.ExcellentCount + 300*g.WingTier
}

// Reuse the real equip path on a scratch player so set losses, percentages,
// luck and equip requirements match the server. Only copy once per bag sync.
func (w *World) previewPower(e *Entity, slots []proto.InvSlot) {
	base := w.combatPower(e)
	before := w.wornSetCounts(e)
	var trial *Entity
	for i, cell := range slots {
		if cell.TplID == 0 {
			continue
		}
		tpl, ok := w.itemTpl(cell.TplID)
		if !ok || tpl.Type != "equip" {
			continue
		}
		if trial == nil {
			copy := *e
			copy.Equip = maps.Clone(e.Equip)
			copy.Dead = false // preview even while waiting for respawn
			trial = &copy
		}
		delta := 0
		if ok, _, slot := w.tryEquip(trial, i); ok {
			old, _ := w.itemTpl(e.Equip[slot].TplID)
			if old.SetID != tpl.SetID {
				after := w.wornSetCounts(trial)
				for _, id := range []int{old.SetID, tpl.SetID} {
					rule := w.setRules()[id]
					for _, b := range rule.Bonuses {
						if (before[id] >= b.Count) != (after[id] >= b.Count) {
							slots[i].SetChanges = append(slots[i].SetChanges, proto.SetChange{
								Name: rule.Name, Before: before[id], After: after[id], Stats: map[string]int{
									"atk": b.Atk, "matk": b.Matk, "def": b.Def, "hp": b.HP, "critPct": b.CritPct, "expPct": b.ExpPct},
							})
						}
					}
				}
			}
			worn := w.combatPower(trial)
			delta = worn - base
			item := trial.Equip[slot]
			for _, rule := range w.upgradeRules() {
				if rule.Kind == "enhance" && rule.Target == item.Level+1 {
					item.Level++
					trial.Equip[slot] = item
					w.recompute(trial, false)
					gain := w.combatPower(trial) - worn
					slots[i].EnhanceGain = &gain
					break
				}
			}
			trial.Inv[i] = e.Inv[i]
			if old, worn := e.Equip[slot]; worn {
				trial.Equip[slot] = old
			} else {
				delete(trial.Equip, slot)
			}
		} else {
			slots[i].EquipBlocked = true
		}
		slots[i].PowerDelta = &delta
	}
}
