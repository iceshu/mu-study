package game

import "time"

// Lifetime successful casts, independent of the purchasable Lv1–3 track.
var masterySteps = [...]int{10, 30, 60, 100, 150}

func mastery(e *Entity, id int) (rank, next int) {
	for i, threshold := range masterySteps {
		if e.SkillPractice[id] < threshold {
			return i, threshold
		}
	}
	return len(masterySteps), 0
}

func practiceSkill(e *Entity, id int) {
	if e.SkillPractice == nil {
		e.SkillPractice = make(map[int]int)
	}
	if _, next := mastery(e, id); next != 0 {
		e.SkillPractice[id]++
		e.dirty = true
	}
}

// Modify a value copy, never the shared catalog. SkillSync and combat use
// the same post-rune stats. Zero variant preserves the original template.
func (w *World) castSkill(e *Entity, s SkillTpl) SkillTpl {
	s = w.content.Rune.apply(e, s)
	rank, _ := mastery(e, s.ID)
	power := 3 * rank
	haste := 0
	if s.Kind == "dash" {
		haste = power
	}
	switch e.SkillVariants[s.ID] {
	case 1:
		switch {
		case s.AOE:
			s.AOERadius++
		case s.Kind == "dash":
			s.Range++
		default:
			power += 15
		}
	case 2:
		haste += 20
	}
	if s.Kind == "buff" {
		s.DurationMs += s.DurationMs * power / 100
	} else if power > 0 {
		s.Mult *= float64(100+power) / 100
	}
	if haste > 0 && s.CDMs > 0 {
		s.CDMs = max(1, s.CDMs*(100-haste)/100)
	}
	return s
}

// Ultimates keep the deadline fixed at cast time, including across relogs
// and rune changes. Ordinary skills retain the existing last-cast semantics.
func (w *World) skillReady(e *Entity, s SkillTpl) time.Time {
	if s.Ultimate {
		return e.ultimateReady
	}
	return e.SkillCD[s.ID].Add(w.effectiveSkillCD(e, s))
}
