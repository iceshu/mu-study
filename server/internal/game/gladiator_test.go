package game

import (
	"path/filepath"
	"testing"
)

func TestGladiatorCurvesAndKit(t *testing.T) {
	c, err := LoadContent(filepath.Join(moduleRoot(t), "configs"))
	if err != nil {
		t.Fatal(err)
	}
	r := &Realm{content: c}
	if !r.StarterClass(7) || r.StarterClass(8) {
		t.Fatal("only the base gladiator may be created")
	}
	w := &World{content: c}
	for _, line := range [][3]int{{1, 7, 2}, {4, 8, 5}} {
		var hp, damage [3]int
		for i, id := range line {
			e := &Entity{Kind: "player", Class: id, Level: 1}
			w.recompute(e, true)
			hp[i] = e.MaxHP
			// Equal 1.5s turns, no mitigation: slash + basic, slash + bolt,
			// or two bolts. Average the two endpoints of the physical roll.
			basic := (e.DmgMin + e.Atk) / 2
			slash := int(float64(e.DmgMin+e.Atk) * c.Skills[101].Mult / 2)
			bolt := magicDamage(e.Matk, c.Skills[201].Mult, 0)
			damage[i] = [3]int{slash + basic, slash + bolt, 2 * bolt}[i]
			if i != 1 {
				continue
			}
			if e.MaxMP != 70 || e.Matk != 5 || e.Atk != 4 || w.effectiveSkillRange(e, c.Skills[0]) != 1 {
				t.Fatalf("class %d invalid base curve or reach", id)
			}
			e.Str += 10
			e.Ene += 8
			e.Vit += 10
			w.recompute(e, true)
			if e.Atk != 6 || e.Matk != 7 || e.MaxMP != 82 || e.MaxHP != hp[i]+10*c.Classes[id].HPPerVit {
				t.Fatalf("class %d did not scale with both offensive stats and vitality", id)
			}
			w.equipStarter(e)
			if len(e.Equip) != 6 || e.Equip["weapon"].TplID != 29 || e.Equip["armor"].TplID != 14 {
				t.Fatalf("class %d starter: %v", id, e.Equip)
			}
			for _, tpl := range []int{1, 9, 10, 31} {
				if c.allowsClass(c.Items[tpl].Classes, id) {
					t.Fatalf("class %d can wear %d", id, tpl)
				}
			}
			if w.skillBar(e) != [4]int{101, 201, 102, 203} || !c.allowsClass(c.Skills[1].Classes, id) {
				t.Fatalf("class %d missing hybrid bar or dash", id)
			}
		}
		if !(hp[0] > hp[1] && hp[1] > hp[2] && damage[0] < damage[1] && damage[1] < damage[2]) {
			t.Fatalf("knight/gladiator/mage hp=%v damage=%v", hp, damage)
		}
	}
}
