package game

import (
	"encoding/json"
	"testing"
)

func TestAttrSyncCombatRates(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	e := &Entity{ID: 1, Kind: "player", Class: 1, Level: 17, Exp: 1250, Str: 68, Agi: 32, Vit: 40, Ene: 21, FreePoints: 5,
		Equip: map[string]Item{"weapon": {TplID: 3, Count: 1, Luck: true, Exc: []string{"excDmg"}}}}
	w.recompute(e, true)
	got := w.attrSyncOf(e)
	panel, err := json.Marshal(got)
	if err != nil {
		t.Fatal(err)
	}
	t.Logf("character_panel_verify fixture: %s", panel)
	if got.AttackRate != 150 || got.DefenseRate != 11 || got.CritRatePct != 5 || got.ExcRatePct != 10 {
		t.Fatalf("unexpected panel ratings: %+v", got)
	}
	w.content.Combat.CritRatePct = 7
	e.Class, e.Agi, e.Str, e.Gear.Luck = 3, 10, 2, 2
	got = w.attrSyncOf(e)
	if got.AttackRate != 101 || got.DefenseRate != 3 || got.CritRatePct != 10 {
		t.Fatalf("half-up PvE ratings or configured luck bonus: %+v", got)
	}
	e.Gear = gearBonus{}
	raw, err := json.Marshal(w.attrSyncOf(e))
	if err != nil {
		t.Fatal(err)
	}
	var fields map[string]any
	if err := json.Unmarshal(raw, &fields); err != nil {
		t.Fatal(err)
	}
	for key, want := range map[string]float64{"attackRate": 101, "defenseRate": 3, "critRatePct": 0, "excRatePct": 0} {
		if fields[key] != want {
			t.Errorf("%s = %v, want %v", key, fields[key], want)
		}
	}
}
