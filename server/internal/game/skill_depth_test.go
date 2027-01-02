package game

import (
	"fmt"
	"testing"
	"time"

	"mirserver/internal/proto"
)

func TestSkillVariantsAndMastery(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	e := &Entity{Kind: "player", Class: 2, Level: 50, Gold: 10000}
	now := time.Now()
	choose := func(p *Entity, id, variant, level int) proto.LearnSkillResult {
		return w.skillRequest(p, proto.LearnSkillReq{SkillID: id, Variant: &variant, Level: level}, now)
	}
	if choose(nil, 202, 1, 0).Msg != msgNotInGame || choose(e, 102, 1, 0).Msg != msgClassMismatch || choose(e, 202, 1, 0).Msg != msgSkillNotLearned {
		t.Fatal("missing variant authorization")
	}
	grantLearned(e, 202, 1)
	e.Level = 14
	if choose(e, 202, 1, 0).Msg != msgLevelTooLow {
		t.Fatal("level gate")
	}
	e.Level = 50
	e.Dead = true
	if choose(e, 202, 1, 0).Msg != msgDead {
		t.Fatal("dead player")
	}
	e.Dead = false
	for _, v := range []int{-1, 0, 3} {
		if choose(e, 202, v, 0).OK {
			t.Fatalf("accepted variant %d", v)
		}
	}
	if choose(e, 202, 1, 2).OK || len(e.SkillVariants) != 0 || !choose(e, 202, 1, 0).OK {
		t.Fatal("mixed request or valid selection")
	}
	base := w.content.Skills[202]
	if got := w.castSkill(e, base); got.AOERadius != 4 || got.CDMs != 6000 || w.content.Skills[202].AOERadius != 3 {
		t.Fatalf("radius %+v", got)
	}
	e.SkillCD = map[int]time.Time{202: now.Add(-5 * time.Second)}
	if choose(e, 202, 2, 0).Msg != msgSkillCooling || e.SkillVariants[202] != 1 {
		t.Fatal("mid-CD swap")
	}
	now = now.Add(time.Second)
	if !choose(e, 202, 2, 0).OK || w.castSkill(e, base).CDMs != 4800 || w.castSkill(e, base).AOERadius != 3 || e.Gold != 10000 {
		t.Fatal("haste or cost")
	}
	if !w.tryLearnSkill(e, 202, 2).OK || e.SkillPractice[202] != 0 {
		t.Fatal("gold cannot buy mastery")
	}
	for n := 1; n <= 160; n++ {
		practiceSkill(e, 202)
		rank, next := mastery(e, 202)
		if n == 9 && rank != 0 || n == 10 && (rank != 1 || next != 30) || n >= 150 && (rank != 5 || next != 0 || e.SkillPractice[202] != 150) {
			t.Fatalf("cast %d: rank %d next %d", n, rank, next)
		}
	}
	if got := w.castSkill(e, base); got.Mult < 1.379 || got.Mult > 1.381 {
		t.Fatalf("mastery multiplier %v", got.Mult)
	}
	for _, id := range []int{0, 1, 201, 203} {
		grantLearned(e, id, 1)
		if !choose(e, id, 1, 0).OK {
			t.Fatalf("variant %d", id)
		}
		raw := w.content.Skills[id]
		s := w.castSkill(e, raw)
		if s.Range <= raw.Range && s.Mult <= raw.Mult && s.DurationMs <= raw.DurationMs {
			t.Fatalf("inert variant %d", id)
		}
	}
}

func TestUltimateGateCastAndRestore(t *testing.T) {
	w := newCombatWorld(t)
	c := loadTestContent(t)
	callWorld(t, w, func(w *World) error {
		w.content = c
		now := time.Now().Truncate(time.Millisecond)
		for job, id := range map[int]int{1: 150, 4: 150, 2: 250, 5: 250, 3: 350, 6: 350, 7: 750, 8: 750} {
			e := &Entity{Class: job, Level: 49, Kind: "player", HP: 100}
			if w.tryLearnSkill(e, id, 1).Msg != msgLevelTooLow {
				return fmt.Errorf("Lv49 class %d", job)
			}
			e.Level = 50
			if !c.Skills[id].Ultimate || !w.tryLearnSkill(e, id, 1).OK {
				return fmt.Errorf("Lv50 class %d", job)
			}
			for other, s := range c.Skills {
				if s.Ultimate && other != id && w.tryLearnSkill(e, other, 1).Msg != msgClassMismatch {
					return fmt.Errorf("foreign ultimate %d class %d", other, job)
				}
			}
			e.Level = 1
			if ok, msg, _, _ := w.tryAttack(e, 2, id, now); ok || msg != msgLevelTooLow {
				return fmt.Errorf("rebirth gate %s", msg)
			}
		}
		e := &Entity{ID: 1, X: 32, Y: 32}
		initPlayer(e)
		e.Class, e.Level, e.MP = 2, 50, 200
		w.entities[1] = e
		w.grid.Add(1, 32, 32)
		for id := int64(2); id <= 3; id++ {
			m := &Entity{ID: id, Kind: "monster", HP: 99999, MaxHP: 99999, X: 33, Y: 30 + int(id)}
			w.entities[id] = m
			w.grid.Add(id, m.X, m.Y)
		}
		if ok, msg, _, _ := w.tryAttack(e, 2, 250, now); ok || msg != msgSkillNotLearned {
			return fmt.Errorf("unlearned ultimate: %s", msg)
		}
		grantLearned(e, 250, 3)
		e.SkillVariants = map[int]int{250: 2}
		e.SkillPractice = map[int]int{250: 9}
		if ok, msg, _, _ := w.tryAttack(e, 2, 250, now); !ok || e.MP != 160 || w.entities[3].HP == 99999 || e.SkillPractice[250] != 10 || e.combo.hits != 1 {
			return fmt.Errorf("splash: %s practice=%v hits=%d", msg, e.SkillPractice, e.combo.hits)
		}
		if ok, msg, _, _ := w.tryAttack(e, 2, 250, now.Add(59*time.Second)); ok || msg != msgSkillCooling || e.SkillPractice[250] != 10 || e.MP != 160 {
			return fmt.Errorf("cooldown: %s", msg)
		}
		row := w.snapshotPlayer(e)
		e.SkillPractice[250] = 0
		restored := &Entity{ID: 1, Kind: "player"}
		w.applyPlayerData(restored, row)
		found := false
		for _, s := range skillSyncOf(w, restored).Skills {
			if s.SkillID == 250 {
				found = s.Mastery == 1 && s.NextPractice == 30 && s.Variant == 2 && s.CDMs == 60000 && s.CooldownMs > 0
			}
		}
		if !found || !restored.ultimateReady.Equal(now.Add(time.Minute)) {
			return fmt.Errorf("restore: %+v", skillSyncOf(w, restored))
		}
		if ok, msg, _, _ := w.tryAttack(e, 2, 250, now.Add(time.Minute)); !ok {
			return fmt.Errorf("deadline: %s", msg)
		}
		return nil
	})
}

func TestSkillComboLinkDamage(t *testing.T) {
	w := newCombatWorld(t)
	c := loadTestContent(t)
	callWorld(t, w, func(w *World) error {
		w.content = c
		e := &Entity{ID: 1, Kind: "player"}
		m := &Entity{ID: 2, Kind: "monster", HP: 5000, MaxHP: 5000}
		for _, hit := range []struct{ ms, id, damage int }{{0, 201, 100}, {3000, 202, 110}, {3000, 202, 110}, {3200, 202, 105}, {3400, 250, 115}, {6401, 201, 100}, {6600, 0, 100}, {6700, 201, 105}} {
			before := m.HP
			w.resolveDamage(e, m, hit.id, 100, time.UnixMilli(int64(hit.ms)), false, false, true)
			if before-m.HP != hit.damage {
				return fmt.Errorf("%+v dealt %d", hit, before-m.HP)
			}
		}
		return nil
	})
}
