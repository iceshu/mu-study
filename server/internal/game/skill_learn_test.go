package game

import (
	"fmt"
	"testing"
	"time"
)

func grantLearned(e *Entity, id, level int) {
	if e.SkillLevel == nil {
		e.SkillLevel = map[int]int{}
	}
	e.SkillLevel[id] = level
}

func TestLearnSkillSuccessDeductsGold(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		hero := &Entity{ID: w.allocID(), Kind: "player", Class: classWarrior, Level: 10, Gold: 5000, X: 50, Y: 55}
		applyClassBase(nil, hero)
		w.recompute(hero, true)
		hero.SkillLevel = map[int]int{}
		hero.SkillExp = map[int]int{}
		w.entities[hero.ID] = hero

		res := w.tryLearnSkill(hero, 101, 1)
		if !res.OK || res.Msg != msgOK || res.Level != 1 || res.Gold != 4000 || hero.Gold != 4000 {
			return fmt.Errorf("learn %+v gold=%d", res, hero.Gold)
		}
		if !hasLearnedSkill(hero, 101) || hero.SkillLevel[101] != 1 {
			return fmt.Errorf("not marked learned: %+v", hero.SkillLevel)
		}
		return nil
	})
}

func TestLearnSkillLevelTooLow(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		hero := &Entity{ID: w.allocID(), Kind: "player", Class: classWarrior, Level: 9, Gold: 99999}
		hero.SkillLevel = map[int]int{}
		res := w.tryLearnSkill(hero, 101, 1)
		if res.OK || res.Msg != msgLevelTooLow || hero.Gold != 99999 {
			return fmt.Errorf("want level too low %+v gold=%d", res, hero.Gold)
		}
		return nil
	})
}

func TestLearnSkillNotEnoughGold(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		hero := &Entity{ID: w.allocID(), Kind: "player", Class: classWarrior, Level: 20, Gold: 500}
		hero.SkillLevel = map[int]int{}
		res := w.tryLearnSkill(hero, 101, 1)
		if res.OK || res.Msg != msgNotEnoughGold || hero.Gold != 500 {
			return fmt.Errorf("want not enough gold %+v gold=%d", res, hero.Gold)
		}
		return nil
	})
}

func TestLearnSkillAlreadyLearned(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		hero := &Entity{ID: w.allocID(), Kind: "player", Class: classWarrior, Level: 20, Gold: 99999}
		grantLearned(hero, 101, 1)
		res := w.tryLearnSkill(hero, 101, 1)
		if res.OK || res.Msg != msgAlreadyLearned || hero.Gold != 99999 {
			return fmt.Errorf("want already learned %+v gold=%d", res, hero.Gold)
		}
		return nil
	})
}

func TestUpgradeSkillSkipLevelRejected(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		hero := &Entity{ID: w.allocID(), Kind: "player", Class: classWarrior, Level: 20, Gold: 99999}
		grantLearned(hero, 101, 1)
		res := w.tryLearnSkill(hero, 101, 3)
		if res.OK || res.Msg != msgBadSkillLevel || hero.Gold != 99999 || hero.SkillLevel[101] != 1 {
			return fmt.Errorf("want bad skill level %+v lv=%d gold=%d", res, hero.SkillLevel[101], hero.Gold)
		}
		return nil
	})
}

func TestUpgradeSkillGoldKeepsExp(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		hero := &Entity{ID: w.allocID(), Kind: "player", Class: classWarrior, Level: 20, Gold: 7000}
		grantLearned(hero, 101, 1)
		// 预先练一点熟练度。
		if hero.SkillExp == nil {
			hero.SkillExp = map[int]int{}
		}
		hero.SkillExp[101] = 120
		res := w.tryLearnSkill(hero, 101, 2)
		if !res.OK || res.Level != 2 || hero.Gold != 5000 || hero.SkillLevel[101] != 2 {
			return fmt.Errorf("upgrade2 %+v gold=%d lv=%d", res, hero.Gold, hero.SkillLevel[101])
		}
		if hero.SkillExp[101] != 120 {
			return fmt.Errorf("exp should be preserved, got %d", hero.SkillExp[101])
		}
		return nil
	})
}

func TestUpgradeSkillGoldSuccess(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		hero := &Entity{ID: w.allocID(), Kind: "player", Class: classWarrior, Level: 20, Gold: 7000}
		grantLearned(hero, 101, 1)
		res := w.tryLearnSkill(hero, 101, 2)
		if !res.OK || res.Level != 2 || hero.Gold != 5000 || hero.SkillLevel[101] != 2 {
			return fmt.Errorf("upgrade2 %+v gold=%d lv=%d", res, hero.Gold, hero.SkillLevel[101])
		}
		res = w.tryLearnSkill(hero, 101, 3)
		if !res.OK || res.Level != 3 || hero.Gold != 0 || hero.SkillLevel[101] != 3 {
			return fmt.Errorf("upgrade3 %+v gold=%d lv=%d", res, hero.Gold, hero.SkillLevel[101])
		}
		return nil
	})
}

func TestUnlearnedSkillCastRejected(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		hero := &Entity{ID: w.allocID(), Kind: "player", Class: classWarrior, Level: 20, X: 50, Y: 55}
		applyClassBase(nil, hero)
		w.recompute(hero, true)
		hero.MP = 100
		hero.SkillLevel = map[int]int{}
		hero.SkillExp = map[int]int{}
		w.entities[hero.ID] = hero
		w.grid.Add(hero.ID, hero.X, hero.Y)
		pad := &Entity{ID: w.allocID(), Kind: "monster", TplID: 1, X: hero.X + 1, Y: hero.Y, HP: 100, MaxHP: 100, SpawnIdx: -1}
		w.entities[pad.ID] = pad
		w.grid.Add(pad.ID, pad.X, pad.Y)

		ok, msg, _, _ := w.tryAttack(hero, pad.ID, 101, time.Unix(1_700_000_000, 0))
		if ok || msg != msgSkillNotLearned {
			return fmt.Errorf("unlearned cast ok=%v msg=%s", ok, msg)
		}
		// Innate basic attack still works.
		ok, msg, _, _ = w.tryAttack(hero, pad.ID, 0, time.Unix(1_700_000_000, 0))
		if !ok || msg != msgOK {
			return fmt.Errorf("innate basic ok=%v msg=%s", ok, msg)
		}
		return nil
	})
}

func TestLegacySkillExpStillUsable(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		hero := &Entity{ID: w.allocID(), Kind: "player", Class: classWarrior, Level: 20, X: 50, Y: 55}
		applyClassBase(nil, hero)
		w.recompute(hero, true)
		hero.MP = 100
		// Legacy: used once so SkillExp>0 but SkillLevel never written as >0.
		hero.SkillLevel = map[int]int{}
		hero.SkillExp = map[int]int{101: 5}
		w.entities[hero.ID] = hero
		w.grid.Add(hero.ID, hero.X, hero.Y)
		pad := &Entity{ID: w.allocID(), Kind: "monster", TplID: 1, X: hero.X + 1, Y: hero.Y, HP: 100, MaxHP: 100, SpawnIdx: -1}
		w.entities[pad.ID] = pad
		w.grid.Add(pad.ID, pad.X, pad.Y)

		if !hasLearnedSkill(hero, 101) {
			return fmt.Errorf("exp legacy should count as learned")
		}
		ok, msg, _, _ := w.tryAttack(hero, pad.ID, 101, time.Unix(1_700_000_000, 0))
		if !ok || msg != msgOK {
			return fmt.Errorf("legacy cast ok=%v msg=%s", ok, msg)
		}
		if reportedSkillLevel(hero, 101) < 1 {
			return fmt.Errorf("reported level %d", reportedSkillLevel(hero, 101))
		}
		return nil
	})
}

func TestSkillConfigLearnDefaults(t *testing.T) {
	c := loadTestContent(t)
	cases := []struct {
		id, req, learn int
	}{
		{0, 0, 0}, {1, 0, 0},
		{101, 10, 1000}, {201, 10, 1000}, {301, 10, 1000},
		{102, 15, 3000}, {202, 15, 3000}, {302, 15, 3000},
		{203, 20, 5000}, {303, 20, 5000},
	}
	for _, tc := range cases {
		sk := c.Skills[tc.id]
		if sk.ReqLevel != tc.req || sk.LearnGold != tc.learn {
			t.Fatalf("skill %d req=%d learn=%d want %d/%d", tc.id, sk.ReqLevel, sk.LearnGold, tc.req, tc.learn)
		}
		if len(sk.UpgradeGold) < 2 || sk.UpgradeGold[0] != 2000 || sk.UpgradeGold[1] != 5000 {
			t.Fatalf("skill %d upgradeGold %+v", tc.id, sk.UpgradeGold)
		}
	}
}
