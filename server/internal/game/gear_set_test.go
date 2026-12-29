package game

import (
	"fmt"
	"math/rand/v2"
	"testing"
)

// TestGearFlatStackOrderAndCaps locks the G14 stacking contract:
//
//	base -> enhance -> add(+4/+8/+12) -> socket -> set(2/4) -> atkLvl -> percents
//
// Caps: enhance <=15, add <=7, socket <=5, set = sum of matching tiers only.
// Bronze and starter leather tiers never pool their counts.
func TestGearFlatStackOrderAndCaps(t *testing.T) {
	w := newCombatWorld(t)
	callWorld(t, w, func(w *World) error {
		w.content = loadTestContent(t)
		h := gearHero(w)
		h.Str, h.Agi = 60, 20
		w.recompute(h, true)
		nakedMin, nakedMax, nakedDef := h.DmgMin, h.Atk, h.Def

		h.Equip["weapon"] = Item{TplID: 3, Count: 1}
		w.recompute(h, true)
		if h.DmgMin != nakedMin+6 || h.Atk != nakedMax+11 {
			return fmt.Errorf("base weapon got %d-%d want %d-%d", h.DmgMin, h.Atk, nakedMin+6, nakedMax+11)
		}
		baseMin, baseMax := h.DmgMin, h.Atk

		h.Equip["weapon"] = Item{TplID: 3, Count: 1, Level: 2}
		w.recompute(h, true)
		if h.DmgMin != baseMin+6 || h.Atk != baseMax+6 {
			return fmt.Errorf("enhance +2 got %d-%d want %d-%d", h.DmgMin, h.Atk, baseMin+6, baseMax+6)
		}
		enhMin, enhMax := h.DmgMin, h.Atk

		h.Equip["weapon"] = Item{TplID: 3, Count: 1, Level: 2, Exc: []string{"add:2"}}
		w.recompute(h, true)
		if h.DmgMin != enhMin+8 || h.Atk != enhMax+8 {
			return fmt.Errorf("add:2 got %d-%d want %d-%d", h.DmgMin, h.Atk, enhMin+8, enhMax+8)
		}
		addMin, addMax := h.DmgMin, h.Atk
		for _, tc := range []struct {
			code string
			flat int
		}{{"add:1", 4}, {"add:3", 12}} {
			h.Equip["weapon"] = Item{TplID: 3, Count: 1, Level: 2, Exc: []string{tc.code}}
			w.recompute(h, true)
			if h.DmgMin != enhMin+tc.flat || h.Atk != enhMax+tc.flat {
				return fmt.Errorf("%s got %d-%d want +%d", tc.code, h.DmgMin, h.Atk, tc.flat)
			}
		}
		h.Equip["weapon"] = Item{TplID: 3, Count: 1, Level: 2, Exc: []string{"add:2"}}
		w.recompute(h, true)

		h.Equip["weapon"] = Item{TplID: 3, Count: 1, Level: 2, Exc: []string{"add:2", "socket:1"}}
		w.recompute(h, true)
		if h.DmgMin != addMin+5 || h.Atk != addMax+5 {
			return fmt.Errorf("socket:1 got %d-%d want %d-%d", h.DmgMin, h.Atk, addMin+5, addMax+5)
		}
		sockMin, sockMax := h.DmgMin, h.Atk

		h.Equip["helmet"] = Item{TplID: 30, Count: 1}
		h.Equip["armor"] = Item{TplID: 31, Count: 1}
		w.recompute(h, true)
		if h.DmgMin != sockMin+4 || h.Atk != sockMax+4 {
			return fmt.Errorf("set 2pc atk got %d-%d want %d-%d", h.DmgMin, h.Atk, sockMin+4, sockMax+4)
		}
		def2 := nakedDef + 8 + 16 + 4
		if h.Def != def2 {
			return fmt.Errorf("set 2pc def got %d want %d", h.Def, def2)
		}
		set2Min, set2Max := h.DmgMin, h.Atk
		h.Equip["pants"] = Item{TplID: 32, Count: 1}
		h.Equip["gloves"] = Item{TplID: 33, Count: 1}
		w.recompute(h, true)
		if h.DmgMin != set2Min+12 || h.Atk != set2Max+12 {
			return fmt.Errorf("set 4pc atk got %d-%d want +12 over 2pc", h.DmgMin, h.Atk)
		}
		def4 := nakedDef + 8 + 16 + 12 + 6 + 4 + 12
		if h.Def != def4 {
			return fmt.Errorf("set 4pc def got %d want %d", h.Def, def4)
		}

		h.Equip = map[string]Item{
			"weapon": {TplID: 3, Count: 1, Level: 15, Exc: []string{"add:7", "socket:1", "socket:2", "socket:3", "socket:4", "socket:5"}},
		}
		w.recompute(h, true)
		wantFlat := 15*3 + 28 + 5*5
		if h.DmgMin != nakedMin+6+wantFlat || h.Atk != nakedMax+11+wantFlat {
			return fmt.Errorf("cap stack got %d-%d want flat +%d", h.DmgMin, h.Atk, wantFlat)
		}
		cappedMin, cappedMax := h.DmgMin, h.Atk

		h.Equip["weapon"] = Item{TplID: 3, Count: 1, Level: 15, Exc: []string{"add:7", "socket:1", "socket:2", "socket:3", "socket:4", "socket:5", "atkPct"}}
		w.recompute(h, true)
		if h.DmgMin != cappedMin*102/100 || h.Atk != cappedMax*102/100 {
			return fmt.Errorf("atkPct after flats got %d-%d want %d-%d", h.DmgMin, h.Atk, cappedMin*102/100, cappedMax*102/100)
		}

		h.Equip = map[string]Item{"helmet": {TplID: 30, Count: 1}}
		w.recompute(h, true)
		if h.Def != nakedDef+8 || h.DmgMin != nakedMin {
			return fmt.Errorf("single set piece leaked bonus def=%d dmg=%d", h.Def, h.DmgMin)
		}
		return nil
	})
}

func TestChaosMachineAddition(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		npc, _, ok := w.findNPC(5)
		if !ok {
			return fmt.Errorf("chaos goblin missing")
		}
		h := gearHero(w)
		h.X, h.Y = npc.X, npc.Y-1
		setup := func() {
			h.Inv = [bagSize]Item{}
			h.Inv[0] = Item{TplID: tplLife, Count: 2}
			h.Inv[1] = Item{TplID: 3, Count: 1, Level: 7}
			h.Gold = 100000
		}
		setup()
		w.rnd = alwaysHigh
		res := w.tryChaos(h, 5, []int{0, 1})
		if !res.OK || res.Success || res.Rate != 50 || h.Inv[0].Count != 1 || len(h.Inv[1].Exc) != 0 || h.Gold != 95000 {
			return fmt.Errorf("add fail %+v gold=%d life=%d exc=%v", res, h.Gold, h.Inv[0].Count, h.Inv[1].Exc)
		}
		setup()
		w.rnd = alwaysLow
		res = w.tryChaos(h, 5, []int{0, 1})
		if !res.OK || !res.Success || fmt.Sprint(h.Inv[1].Exc) != "[add:1]" || h.Inv[0].Count != 1 {
			return fmt.Errorf("add success %+v exc=%v life=%d", res, h.Inv[1].Exc, h.Inv[0].Count)
		}
		w.rnd = alwaysLow
		res = w.tryChaos(h, 5, []int{0, 1})
		if !res.OK || !res.Success || fmt.Sprint(h.Inv[1].Exc) != "[add:2]" {
			return fmt.Errorf("add rank2 %+v exc=%v", res, h.Inv[1].Exc)
		}
		h.Equip["weapon"] = h.Inv[1]
		w.recompute(h, true)
		withAdd := h.Atk
		h.Equip["weapon"] = Item{TplID: 3, Count: 1, Level: 7}
		w.recompute(h, true)
		if withAdd != h.Atk+8 {
			return fmt.Errorf("chaos add combat +8 missing: with=%d without=%d", withAdd, h.Atk)
		}
		h.Inv[1].Exc = []string{"add:7"}
		h.Inv[0] = Item{TplID: tplLife, Count: 1}
		gold := h.Gold
		if r := w.tryChaos(h, 5, []int{0, 1}); r.OK || r.Msg != msgMaxLevel || h.Gold != gold || h.Inv[0].Count != 1 {
			return fmt.Errorf("add cap mutated %+v", r)
		}
		return nil
	})
}

func TestChaosAdditionPreservesWingRecipe(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		npc, _, ok := w.findNPC(5)
		if !ok {
			return fmt.Errorf("chaos goblin missing")
		}
		h := gearHero(w)
		h.X, h.Y = npc.X, npc.Y-1
		h.Inv = [bagSize]Item{}
		h.Inv[0] = Item{TplID: tplChaos, Count: 1}
		h.Inv[1] = Item{TplID: 3, Count: 1, Level: 4}
		h.Inv[2] = Item{TplID: tplBless, Count: 2}
		h.Gold = chaosGold
		w.rnd = alwaysLow
		res := w.tryChaos(h, 5, []int{0, 1, 2})
		if !res.OK || !res.Success || res.ResultTplID != 403 || bagCount(h, 403) != 1 {
			return fmt.Errorf("wing recipe broken %+v wings=%d", res, bagCount(h, 403))
		}
		return nil
	})
}

func TestSetThresholdsEquipPowerAndClass(t *testing.T) {
	w := newCombatWorld(t)
	content := loadTestContent(t)
	callWorld(t, w, func(w *World) error {
		w.content = content
		h := gearHero(w)
		h.Str, h.Agi, h.Level = 90, 90, 50
		w.recompute(h, true)
		baseHP := h.MaxHP
		var five int
		for i, id := range []int{30, 31, 32, 28, 5, 403} {
			h.Inv[0] = Item{TplID: id, Count: 1}
			if ok, msg, _ := w.tryEquip(h, 0); !ok {
				return fmt.Errorf("equip %d: %s", id, msg)
			}
			want := []int{0, 4, 4, 16, 16, 16}[i]
			b := w.setBonus(h)
			if b.Atk != want || b.Def != want || i < 5 && (b.HP != 0 || b.ExpPct != 0 || b.CritPct != 0) {
				return fmt.Errorf("%d pieces: %+v", i+1, b)
			}
			if i == 4 {
				five = w.combatPower(h)
			}
		}
		if h.MaxHP != baseHP+60 || w.critRatePct(h) != 3 || h.Gear.SetExpPct != 5 || w.combatPower(h) != five+300+10*8+60*2+3*20 {
			return fmt.Errorf("full set %+v", h.Gear)
		}
		w.grantExp(h, 100)
		if h.Exp != 105 {
			return fmt.Errorf("full set xp %d", h.Exp)
		}
		if ok, msg := w.tryUnequip(h, "wings"); !ok || w.combatPower(h) != five || h.MaxHP != baseHP || w.critRatePct(h) != 0 || h.Gear.SetExpPct != 0 {
			return fmt.Errorf("unequip %s: %+v", msg, h.Gear)
		}
		h.Class = classMage
		if ok, msg, _ := w.tryEquip(h, 0); ok || msg != msgClassMismatch || w.setBonus(h) != (SetBonusTier{}) {
			return fmt.Errorf("wrong class: %s", msg)
		}
		return nil
	})
}

func TestSetBonusRequiresMatchingSetID(t *testing.T) {
	w := newCombatWorld(t)
	callWorld(t, w, func(w *World) error {
		w.content = loadTestContent(t)
		base := gearHero(w)
		base.Str = 60
		w.recompute(base, true)
		h := gearHero(w)
		h.Str = 60
		h.Equip["helmet"] = Item{TplID: 30, Count: 1}
		h.Equip["armor"] = Item{TplID: 19, Count: 1}
		w.recompute(h, true)
		if h.Def != base.Def+8+9 || h.DmgMin != base.DmgMin {
			return fmt.Errorf("mixed set leaked atk/def: def=%d want %d dmg=%d want %d", h.Def, base.Def+8+9, h.DmgMin, base.DmgMin)
		}
		return nil
	})
}

func TestUpgradeAdditionViaEnhanceStillWorks(t *testing.T) {
	w := newCombatWorld(t)
	callWorld(t, w, func(w *World) error {
		w.content = loadTestContent(t)
		h := gearHero(w)
		h.Gold = 1000000
		h.Inv[0] = Item{TplID: 3, Count: 1, Level: 7}
		h.Inv[1] = Item{TplID: tplLife, Count: 1}
		w.rnd = rand.New(fixedSource(1 << 53))
		r := w.tryEnhance(h, 0, 1)
		if !r.OK || !r.Success || fmt.Sprint(h.Inv[0].Exc) != "[add:1]" {
			return fmt.Errorf("enhance add %+v exc=%v", r, h.Inv[0].Exc)
		}
		return nil
	})
}
