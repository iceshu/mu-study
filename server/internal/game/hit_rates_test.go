package game

import "testing"

func TestAttackingMonstersHaveHitRates(t *testing.T) {
	c := loadTestContent(t)
	for id, monster := range c.Monsters {
		if monster.DamageMax > 0 && (monster.AttackRate <= 0 || monster.DefenseRate <= 0) {
			t.Errorf("tpl %d (%s) damageMax=%d has nonpositive rates %d/%d", id, monster.Name, monster.DamageMax, monster.AttackRate, monster.DefenseRate)
		}
	}
	for _, id := range []int{26, 27} {
		monster, ok := c.Monsters[id]
		if !ok || monster.AttackRate != 0 || monster.DefenseRate != 0 {
			t.Errorf("static tpl %d must retain zero rates: %+v", id, monster)
		}
	}
}

func TestHighLevelMonsterHitChance(t *testing.T) {
	c := loadTestContent(t)
	w := &World{content: c}
	hero := &Entity{Kind: "player", Class: classWarrior, Level: 175, Agi: 300, Str: 28}
	monster := &Entity{Kind: "monster", TplID: 50}
	if _, ok := c.Monsters[monster.TplID]; !ok {
		t.Fatal("missing Medusa template")
	}
	chance := getHitChanceTo(w.attackRateOf(hero, false), w.defenseRateOf(monster, false), c.combatRules().HitChanceFloor)
	if !(chance > 0.03 && chance < 1.0) {
		t.Fatalf("level-175 player vs Medusa: chance=%g, want strictly between 0.03 and 1", chance)
	}
}
