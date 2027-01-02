package game

import (
	"sort"
	"testing"
	"time"
)

// Single adjacent dummy, no evasion or crit gear. Average all integer rolls
// after rounding and armor so that the balance gate never depends on RNG.
func dummyHit(w *World, e *Entity, s SkillTpl, armor, bonus int) float64 {
	boost := func(n int) int { return n + n*bonus/100 }
	mult := effectiveMult(s.Mult, 1)
	if s.Kind == "magic" || (s.ID == 0 && w.rootClassOf(e.Class) == classMage) {
		return float64(boost(magicDamage(e.Matk, mult, armor)))
	}
	total := 0
	for roll := e.DmgMin; roll <= e.Atk; roll++ {
		total += boost(applyDamageFormula(roll, mult, armor, 0))
	}
	return float64(total) / float64(e.Atk-e.DmgMin+1)
}

func simulateRotation(c *Content, class, level int) (dps, ttk float64) {
	e := &Entity{Kind: "player", Class: class, Level: level, ID: 1}
	applyClassBase(c, e)
	points := (level - 1) * (freePointsPerLevel - 2)
	e.Agi += level - 1
	e.Vit += level - 1
	if class == classMage {
		e.Ene += points
	} else {
		e.Str += points
	}
	w := &World{content: c, entities: map[int64]*Entity{1: e}}
	w.equipStarter(e)
	type attack struct {
		skill  SkillTpl
		damage float64
		ready  time.Duration
	}
	var rotation []attack
	for _, s := range c.Skills {
		if (s.Kind == "phys" || s.Kind == "magic") && s.ReqLevel <= level && c.allowsClass(s.Classes, class) {
			rotation = append(rotation, attack{s, dummyHit(w, e, s, level/5, 0), 0})
		}
	}
	sort.Slice(rotation, func(i, j int) bool {
		a, b := rotation[i], rotation[j]
		if a.damage == b.damage {
			return a.skill.ID < b.skill.ID
		}
		return a.damage > b.damage
	})
	const step = 200 * time.Millisecond
	const window = 30 * time.Second
	var damage float64
	potion := c.Items[102].Amount
	for now := time.Duration(0); now < window; now += step {
		if now > 0 && now%(3*time.Second) == 0 && e.MP < e.MaxMP/2 {
			e.MP = min(e.MaxMP, e.MP+potion)
		}
		// Independent cooldowns: send each ready attack once this tick.
		for i := range rotation {
			a := &rotation[i]
			if now < a.ready || a.skill.MP > e.MP {
				continue
			}
			e.MP -= a.skill.MP
			a.ready = now + w.effectiveSkillCD(e, a.skill)
			bonus := 0
			if combo := c.Combo.hit(e, time.Unix(1, 0).Add(now)); combo != nil {
				bonus = combo.Bonus
			}
			damage += dummyHit(w, e, a.skill, level/5, bonus)
			if ttk == 0 && damage >= float64(level*60) {
				ttk = (now + step).Seconds()
			}
		}
		w.tickRegen(step.Seconds())
	}
	return damage / window.Seconds(), ttk
}

func TestClassBalance(t *testing.T) {
	c := loadTestContent(t)
	for _, level := range []int{15, 30, 60} {
		var low, high, fast, slow float64
		for _, class := range []int{1, 2, 3, 7} {
			dps, ttk := simulateRotation(c, class, level)
			t.Logf("Lv%d class %d: %.2f DPS, %.1fs TTK", level, class, dps, ttk)
			if dps <= 0 || ttk <= 0 {
				t.Errorf("Lv%d class %d failed to kill dummy", level, class)
			}
			if low == 0 || dps < low {
				low = dps
			}
			high = max(high, dps)
			if fast == 0 || ttk < fast {
				fast = ttk
			}
			slow = max(slow, ttk)
		}
		if high > 1.25*low || slow > 1.25*fast {
			t.Errorf("Lv%d: DPS ratio %.3f, TTK ratio %.3f (limit 1.25)", level, high/low, slow/fast)
		}
	}
}
