package game

import (
	"encoding/json"
	"path/filepath"
	"sync/atomic"
	"testing"
	"time"

	gamemap "mirserver/internal/game/map"
	"mirserver/internal/proto"
)

func mountedWorld(t *testing.T) (*World, *Entity) {
	t.Helper()
	m, err := gamemap.Load(filepath.Join(moduleRoot(t), "configs/maps/dungeon.tmj"))
	if err != nil {
		t.Fatal(err)
	}
	w := newWorld("dungeon", m, nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	e := &Entity{ID: 1, Kind: "player", HP: 100, MaxHP: 100, X: 5, Y: 7}
	w.entities[e.ID] = e
	w.grid.Add(e.ID, e.X, e.Y)
	e.mounts.Equipped = 1
	e.mounts.Owned = 1
	if msg := w.mountAction(e, "summon", 1, 0); msg != "" {
		t.Fatal(msg)
	}
	return w, e
}

func TestMountSprint(t *testing.T) {
	w, e := mountedWorld(t)
	sprint := func() bool { return w.mountAction(e, "sprint", 999, -1) == "" }
	w.ride(e, 0)
	if sprint() {
		t.Fatal("on foot")
	}
	w.ride(e, 1)
	e.PetrifiedUntil = time.Now().Add(time.Minute)
	if sprint() {
		t.Fatal("petrified")
	}
	e.PetrifiedUntil = time.Time{}
	if !sprint() || sprint() || e.Speed != 11 || e.rideEffort.spent != 40 {
		t.Fatal(e.rideEffort, e.Speed)
	}
	e.setPath([]Point{{X: 5, Y: 8}}, false)
	w.tickMove(.095)
	if e.Y != 8 {
		t.Fatal("boost not applied")
	}
	w.tickMove(2.905)
	if e.Speed != 8.8 || !sprint() {
		t.Fatal("expiry")
	}
	w.ride(e, 0)
	w.ride(e, 1)
	if sprint() || e.Speed != 8.8 {
		t.Fatal("remount reset")
	}
	w.tickMove(2)
	if !sprint() || e.rideEffort.spent != 100 {
		t.Fatal("recovery", e.rideEffort)
	}
	w.tickMove(30)
	if e.rideEffort.spent != 0 || e.Speed != 8.8 {
		t.Fatal("cap")
	}
}

func TestMountStateWire(t *testing.T) {
	w, e := mountedWorld(t)
	if msg := w.mountAction(e, "sprint", 0, 0); msg != "" {
		t.Fatal(msg)
	}
	wire := func() map[string]any {
		t.Helper()
		b, err := json.Marshal(w.mountState(e, ""))
		if err != nil {
			t.Fatal(err)
		}
		var state map[string]any
		if err = json.Unmarshal(b, &state); err != nil {
			t.Fatal(err)
		}
		return state
	}
	state := wire()
	if state["mount"] != float64(1) || state["speed"] != float64(11) || state["stamina"] != float64(60) || state["sprinting"] != true || len(state["rows"].([]any)) != 4 || state["stable"] == nil || state["race"] == nil {
		t.Fatal("1127", state)
	}
	w.applyDamage(nil, e, 0, 22, time.Now(), false)
	state = wire()
	peer := w.riderState(e)
	if state["mount"] != float64(0) || state["speed"] != float64(8) || state["sprinting"] != false || peer["mount"] != 0 || peer["id"] != e.ID {
		t.Fatal("unseat sync", state, peer)
	}
}

func TestMountedCombat(t *testing.T) {
	w, e := mountedWorld(t)
	now := time.Now()
	mob := &Entity{ID: 2, Kind: "monster", HP: 200, MaxHP: 200}
	w.applyDamage(e, mob, 0, 100, now, false)
	if mob.HP != 110 || e.riding != 1 {
		t.Fatal("attack", mob.HP)
	}
	w.broadcastElementDamage(mob, e, 0, 0, false, false, true, "", nil)
	w.applyDamage(mob, e, 0, 21, now, false)
	if e.HP != 81 || e.riding != 1 {
		t.Fatal("mitigation", e.HP)
	}
	w.applyDamage(mob, e, 0, 22, now, false)
	if e.HP != 61 || w.snapshots([]int64{1})[0].Mount != 0 || e.Speed != 8 || w.mountAction(e, "summon", 1, 0) == "" {
		t.Fatal("threshold / combat lock")
	}
}

func TestMountJump(t *testing.T) {
	w, e := mountedWorld(t)
	now := time.Now()
	jump := func() bool { return w.rideMove(e, "jump", now) == "" }
	if ok, _ := e.acceptMove(w, []Point{{X: 6, Y: 7}, {X: 7, Y: 7}}, now); ok {
		t.Fatal("walk through stone")
	}
	e.X, e.Y = 18, 14 // Thin, continuous wall at y=15.
	if jump() {
		t.Fatal("continuous wall")
	}
	e.X, e.Y = 5, 7
	w.blockers = map[Point]bool{{X: 7, Y: 7}: true}
	if jump() {
		t.Fatal("blocked landing")
	}
	w.blockers = map[Point]bool{{X: 6, Y: 7}: true}
	if jump() {
		t.Fatal("gate")
	}
	w.blockers = nil
	e.Y = 6
	if jump() {
		t.Fatal("open ground")
	}
	e.Y = 7
	e.rideEffort.spent = 90
	if jump() {
		t.Fatal("exhausted")
	}
	e.rideEffort.spent = 0
	e.setPath([]Point{{X: 5, Y: 8}}, false)
	if !jump() || jump() || e.X != 7 || e.Y != 7 || len(e.Path) != 0 || e.rideEffort.spent != 20 || !e.DashUntil.Equal(now.Add(250*time.Millisecond)) {
		t.Fatal("jump state")
	}
	now = e.DashUntil
	if !jump() || e.X != 5 {
		t.Fatal("return")
	}
}

func TestMountJumpWire(t *testing.T) {
	for _, jump := range []bool{false, true} {
		b, err := json.Marshal(proto.EntityMove{EntityID: 1, MountJump: jump, Speed: 8, Path: []proto.Point{{X: 5, Y: 7}, {X: 7, Y: 7}}})
		if err != nil {
			t.Fatal(err)
		}
		var p map[string]any
		if err = json.Unmarshal(b, &p); err != nil {
			t.Fatal(err)
		}
		if _, ok := p["mountJump"]; ok != jump || p["skillId"] != nil || p["entityId"] != float64(1) || len(p["path"].([]any)) != 2 {
			t.Fatal(string(b))
		}
	}
}
