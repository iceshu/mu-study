package game

import (
	"encoding/json"
	"fmt"
	"mirserver/internal/proto"
	"testing"
	"time"
)

func TestDashAuthority(t *testing.T) {
	w := newCombatWorld(t)
	content := loadTestContent(t)
	callWorld(t, w, func(w *World) error {
		w.content = content
		e := &Entity{ID: 1, Kind: "player", X: 32, Y: 32, SpawnIdx: -1}
		initPlayer(e)
		w.entities[e.ID] = e
		w.grid.Add(e.ID, e.X, e.Y)
		now := time.Now()
		var req proto.AttackReq
		if err := json.Unmarshal([]byte(`{"targetId":0,"skillId":1,"direction":{"x":1,"y":0}}`), &req); err != nil {
			return err
		}
		for class := 1; class <= 3; class++ {
			e.Class = class
			e.X = 32
			e.Y = 32
			e.SkillCD = nil
			if ok, msg, _, _ := w.tryAttack(e, req.TargetID, req.SkillID, now, req.Direction); !ok || e.X != 35 || e.Y != 32 {
				return fmt.Errorf("class %d dash: %v %s pos %d,%d", class, ok, msg, e.X, e.Y)
			}
			if ok, msg, _, _ := w.tryAttack(e, 0, 1, now.Add(time.Second), req.Direction); ok || msg != msgSkillCooling || e.X != 35 {
				return fmt.Errorf("cooldown not enforced")
			}
		}
		if skillSyncOf(w, e).Skills[1].CooldownMs <= 0 {
			return fmt.Errorf("missing authoritative cooldown")
		}
		e.SkillCD = nil
		if ok, _, _, _ := w.tryAttack(e, 0, 1, now, &proto.Point{X: 30, Y: 0}); ok {
			return fmt.Errorf("accepted arbitrary distance direction")
		}
		e.X = 32
		e.Y = 32
		w.blockers = map[Point]bool{{X: 34, Y: 32}: true}
		if ok, _, _, _ := w.tryAttack(e, 0, 1, now, req.Direction); !ok || e.X != 33 {
			return fmt.Errorf("wall not stopping dash")
		}
		e.SkillCD = nil
		if ok, _, _, _ := w.tryAttack(e, 0, 1, now, req.Direction); ok || e.X != 33 {
			return fmt.Errorf("immediate wall accepted")
		}
		delete(w.blockers, Point{X: 34, Y: 32})
		w.entities[2] = &Entity{ID: 2, Kind: "npc", X: 34, Y: 32, HP: 1}
		if ok, _, _, _ := w.tryAttack(e, 0, 1, now, req.Direction); ok {
			return fmt.Errorf("occupied tile accepted")
		}
		delete(w.entities, 2)
		e.X = 32
		e.Y = 32
		e.Facing = Point{X: 0, Y: 1}
		if ok, _, _, _ := w.tryAttack(e, 0, 1, now); !ok || e.Y != 35 {
			return fmt.Errorf("facing fallback failed")
		}
		e.SkillCD = nil
		e.X, e.Y = 0, 0
		if ok, _, _, _ := w.tryAttack(e, 0, 1, now, &proto.Point{X: -1, Y: 0}); ok || e.X != 0 {
			return fmt.Errorf("out of bounds dash accepted")
		}
		e.Dead = true
		if ok, _, _, _ := w.tryAttack(e, 0, 1, now, req.Direction); ok {
			return fmt.Errorf("dead dash accepted")
		}
		return nil
	})
}
