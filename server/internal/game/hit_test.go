package game

import (
	"testing"
)

func TestGetHitChanceToOpenMU(t *testing.T) {
	if c := getHitChanceTo(100, 40, 0.03); c < 0.599 || c > 0.601 {
		t.Fatalf("chance %v", c)
	}
	if c := getHitChanceTo(10, 10, 0.03); c != 0.03 {
		t.Fatalf("equal rates floor %v", c)
	}
	if c := getHitChanceTo(5, 20, 0.03); c != 0.03 {
		t.Fatalf("overrate floor %v", c)
	}
}

func TestRollHitAlwaysLowHigh(t *testing.T) {
	w := newCombatWorld(t)
	content := loadTestContent(t)
	callWorld(t, w, func(w *World) error {
		w.content = content
		hero := &Entity{Kind: "player", Class: classWarrior, Level: 1, Str: 28, Agi: 20}
		initPlayer(hero)
		// Equip a lucky item so rollCrit can proc; monsters have no Gear.Luck.
		hero.Equip = map[string]Item{"weapon": {TplID: 3, Count: 1, Luck: true}}
		w.recompute(hero, true)
		mob := &Entity{Kind: "monster", TplID: 1}
		w.rnd = alwaysLow
		if !w.rollHit(hero, mob) {
			return errString("alwaysLow must hit")
		}
		if !w.rollCrit(hero) {
			return errString("alwaysLow crits at 5%")
		}
		w.rnd = alwaysHigh
		if w.rollHit(hero, mob) {
			return errString("alwaysHigh should miss vs spider rates")
		}
		if w.rollCrit(hero) {
			return errString("alwaysHigh must not crit")
		}
		// Static gate/crystal deliberately retain zero defense and are always hittable.
		for _, tpl := range []int{26, 27} {
			object := &Entity{Kind: "monster", TplID: tpl}
			if !w.rollHit(hero, object) {
				return errString("zero-rate static object must always be hittable")
			}
		}
		far := &Entity{Kind: "monster", TplID: 9}
		if w.rollHit(hero, far) || w.rollHit(far, hero) {
			return errString("alwaysHigh must miss in both directions with populated rates")
		}
		return nil
	})
}

func TestMonsterRatesLoaded(t *testing.T) {
	c := loadTestContent(t)
	want := map[int][2]int{
		1: {8, 1}, 2: {18, 3}, 3: {28, 6}, 4: {39, 9},
		5: {50, 12}, 6: {62, 14}, 7: {80, 18}, 8: {93, 22},
	}
	for id, pair := range want {
		m := c.Monsters[id]
		if m.AttackRate != pair[0] || m.DefenseRate != pair[1] {
			t.Fatalf("tpl %d rates %d/%d want %v", id, m.AttackRate, m.DefenseRate, pair)
		}
	}
	if c.Monsters[9].AttackRate <= 0 || c.Combat.CritRatePct != 5 {
		t.Fatalf("tpl9=%d combat=%+v", c.Monsters[9].AttackRate, c.Combat)
	}
}

type errString string

func (e errString) Error() string { return string(e) }
