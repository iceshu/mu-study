package game

import (
	"fmt"
	"testing"
	"time"

	"mirserver/internal/proto"
)

func TestExpandedSkillGates(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		for _, tc := range []struct{ id, job, wrong, level, cost int }{
			{103, 1, 2, 5, 500}, {104, 1, 3, 25, 8000}, {204, 2, 7, 5, 500}, {205, 2, 1, 25, 8000}, {206, 2, 3, 30, 12000}, {304, 3, 1, 5, 500}, {305, 3, 2, 25, 8000},
			{103, 7, 3, 5, 500}, {104, 7, 2, 25, 8000}, {205, 7, 3, 25, 8000}, {206, 7, 1, 30, 12000},
		} {
			e := &Entity{ID: w.allocID(), Kind: "player", Class: tc.wrong, Level: tc.level, Gold: tc.cost}
			if res := w.tryLearnSkill(e, tc.id, 1); res.OK || res.Msg != msgClassMismatch {
				return fmt.Errorf("class %d skill %d: %+v", tc.wrong, tc.id, res)
			}
			e.Class = tc.job
			e.Level--
			if res := w.tryLearnSkill(e, tc.id, 1); res.OK || res.Msg != msgLevelTooLow {
				return fmt.Errorf("level gate %d: %+v", tc.id, res)
			}
			e.Level++
			bar := w.skillBar(e)
			bar[0] = tc.id
			if w.validBar(e, bar) {
				return fmt.Errorf("locked extra %d accepted", tc.id)
			}
			if res := w.tryLearnSkill(e, tc.id, 1); !res.OK || e.Gold != 0 || !w.validBar(e, bar) {
				return fmt.Errorf("learn/equip %d: %+v", tc.id, res)
			}
		}
		return nil
	})
}

func TestTeleportWalkable(t *testing.T) {
	w := newCombatWorld(t)
	c := loadTestContent(t)
	callWorld(t, w, func(w *World) error {
		w.content = c
		e := &Entity{ID: 1, Kind: "player", X: 32, Y: 32, SpawnIdx: -1}
		initPlayer(e)
		e.Class = 2
		grantLearned(e, 206, 1)
		w.entities[e.ID] = e
		w.grid.Add(e.ID, e.X, e.Y)
		now := time.Now()
		dir := &proto.Point{X: 1}
		e.MP = 17
		if ok, msg, _, _ := w.tryAttack(e, 0, 206, now, dir); ok || msg != msgNotEnoughMP {
			return fmt.Errorf("MP gate %s", msg)
		}
		e.MP = 36
		w.blockers = map[Point]bool{{X: 33, Y: 32}: true}
		if ok, _, _, _ := w.tryAttack(e, 0, 206, now, dir); ok || e.X != 32 || e.MP != 36 {
			return fmt.Errorf("blocked cast moved or charged")
		}
		w.blockers = nil
		if ok, msg, _, _ := w.tryAttack(e, 0, 206, now, dir); !ok || e.X != 38 || e.MP != 18 {
			return fmt.Errorf("six tiles: %s x=%d mp=%d", msg, e.X, e.MP)
		}
		w.blockers = map[Point]bool{{X: 41, Y: 32}: true}
		if ok, msg, _, _ := w.tryAttack(e, 0, 206, now.Add(time.Minute), dir); !ok || e.X != 40 || e.MP != 0 {
			return fmt.Errorf("wall: %s x=%d mp=%d", msg, e.X, e.MP)
		}
		return nil
	})
}

func TestExpandedAOEAndGuardian(t *testing.T) {
	w := newCombatWorld(t)
	c := loadTestContent(t)
	callWorld(t, w, func(w *World) error {
		w.content = c
		e := &Entity{ID: 1, Kind: "player", X: 32, Y: 32, SpawnIdx: -1}
		initPlayer(e)
		e.MP = 100
		w.entities[e.ID] = e
		w.grid.Add(e.ID, e.X, e.Y)
		for id := int64(2); id <= 3; id++ {
			m := &Entity{ID: id, Kind: "monster", X: 33, Y: 30 + int(id), HP: 1000, MaxHP: 1000, SpawnIdx: -1}
			w.entities[id] = m
			w.grid.Add(id, m.X, m.Y)
		}
		now := time.Now()
		for _, id := range []int{104, 205} {
			e.Class = c.Skills[id].Classes[0]
			grantLearned(e, id, 1)
			hp1, hp2 := w.entities[2].HP, w.entities[3].HP
			if ok, msg, _, _ := w.tryAttack(e, 2, id, now); !ok || w.entities[2].HP >= hp1 || w.entities[3].HP >= hp2 {
				return fmt.Errorf("skill %d failed multi-hit: %s", id, msg)
			}
		}
		e.Class = 3
		grantLearned(e, 305, 1)
		if ok, msg, _, _ := w.tryAttack(e, 0, 305, now); !ok || e.ShieldSkill != 305 || e.ShieldPct != 30 || !e.ShieldUntil.Equal(now.Add(20*time.Second)) {
			return fmt.Errorf("guardian buff: %s", msg)
		}
		return nil
	})
}
