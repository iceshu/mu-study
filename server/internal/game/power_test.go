package game

import "testing"

func TestPowerMonotonic(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	e := &Entity{Kind: "player", Level: 17, Atk: 24, MaxHP: 230, MaxMP: 43}
	base := w.combatPower(e)
	for name, stat := range map[string]*int{
		"level": &e.Level, "atk": &e.Atk, "matk": &e.Matk, "def": &e.Def, "mdef": &e.Mdef,
		"maxHP": &e.MaxHP, "maxMP": &e.MaxMP, "crit via luck": &e.Gear.Luck, "exc rate": &e.Gear.ExcRate,
		"enhance": &e.Gear.EnhanceSum, "excellent": &e.Gear.ExcellentCount, "wing": &e.Gear.WingTier,
	} {
		*stat++
		if w.combatPower(e) <= base {
			t.Errorf("%s did not increase power", name)
		}
		*stat--
	}
	e.HP, e.MP = e.MaxHP, e.MaxMP
	if w.attrSyncOf(e).Power != base {
		t.Fatal("current vitals affected rating")
	}
}

func TestPowerSwapPreview(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	e := &Entity{Kind: "player", Class: 1, Level: 17, Str: 68, Agi: 32, Vit: 40, Ene: 21,
		Equip: map[string]Item{"weapon": {TplID: 3, Count: 1, Luck: true, Exc: []string{"excDmg"}}}}
	e.Inv[0] = Item{TplID: 403, Count: 1}
	e.Inv[1] = Item{TplID: 413, Count: 1}
	e.Inv[2] = Item{TplID: 1, Count: 1, Level: 2, Exc: []string{"hpKill", "add:1", "socket:1"}}
	w.recompute(e, true)
	base := w.attrSyncOf(e).Power
	s := w.inventorySyncOf(e).Slots
	if base != 2117 || w.combatPower(e) != base || len(e.Equip) != 1 || s[3].PowerDelta != nil {
		t.Fatal("bad base or preview mutated player")
	}
	if *s[0].PowerDelta != 380 || *s[1].PowerDelta != 744 || *s[2].PowerDelta >= 0 {
		t.Fatal("incorrect wing tier or weapon loss")
	}
	if ok, msg, _ := w.tryEquip(e, 2); !ok {
		t.Fatal(msg)
	}
	if e.Gear.ExcellentCount != 1 || e.Gear.EnhanceSum != 2 || w.attrSyncOf(e).Power != base+*s[2].PowerDelta {
		t.Fatal("preview disagrees with equipped stats")
	}
	item := e.Equip["weapon"]
	item.Level++
	e.Equip["weapon"] = item
	w.recompute(e, false)
	if s[2].EnhanceGain == nil || *s[2].EnhanceGain <= 0 || w.combatPower(e) != base+*s[2].PowerDelta+*s[2].EnhanceGain {
		t.Fatal("next level preview disagrees with equipped stats")
	}
}
