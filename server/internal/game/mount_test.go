package game

import (
	"sync/atomic"
	"testing"
	"time"
)

func TestMountLifecycle(t *testing.T) {
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	e := &Entity{ID: 1, Kind: "player", Class: 1, Level: 1, Name: "rider"}
	w.recompute(e, true)
	w.entities[1] = e
	action := func(a string, id, fee int, pass bool) {
		t.Helper()
		msg := w.mountAction(e, a, id, fee)
		if (msg == "") != pass {
			t.Fatalf("%s %d: %q", a, id, msg)
		}
	}
	for i := 1; i <= 4; i++ {
		action("unlock", i, 5000, false)
		action("equip", i, 0, false)
		action("summon", i, 0, false)
	}
	e.Gold = 10000
	e.tower.Best = 10
	e.ach.Rank = 10
	e.ach.Unlocked = 1 << 14
	action("unlock", 1, 0, false)
	def, hp := e.Def, e.MaxHP
	for i := 1; i <= 4; i++ {
		action("unlock", i, 5000, true)
		if i == 4 && e.MaxHP != hp+20 {
			t.Fatal("mount set reward", e.MaxHP-hp)
		}
		action("unlock", i, 5000, false)
		action("equip", i, 0, true)
		action("summon", i, 0, true)
		e.setPath([]Point{{X: 1}}, false)
		if e.Speed != 8*float64(100+i*10)/100 || e.Speed > 11.2 || w.snapshots([]int64{1})[0].Mount != i {
			t.Fatal("speed/AOI", e.Speed)
		}
	}
	if e.Gold != 5000 || e.Def != def+5 {
		t.Fatal("cost or stacking")
	}
	e.mounts.Stars = [4]int{2, 3, 6, 10}
	w.recompute(e, false)
	if e.MaxHP != hp+70 {
		t.Fatal("mount skills", e.MaxHP-hp)
	}
	e.mounts.Stars = [4]int{}
	w.recompute(e, false)
	now := time.Now()
	for i := 0; i < 80; i++ {
		if !e.takeMoveToken(now.Add(time.Duration(i) * 90 * time.Millisecond)) {
			t.Fatal("mounted joystick throttled")
		}
	}
	var restored Entity
	w.applyPlayerData(&restored, w.snapshotPlayer(e))
	if restored.mounts != e.mounts || restored.riding != 0 {
		t.Fatal("save/transfer")
	}
	w.applyDamage(nil, e, 0, e.MaxHP/2, time.Now(), false)
	if e.riding != 0 || e.Speed != 8 {
		t.Fatal("combat")
	}
	action("summon", 4, 0, false)
	e.LastCombatAt = time.Time{}
	e.PKMode = true
	action("summon", 4, 0, false)
	e.PKMode = false
	w.instance = true
	action("summon", 4, 0, false)
	w.instance = false
	action("summon", 4, 0, true)
	action("dismiss", 4, 0, true)
	e.riding = 99
	if e.walkSpeed() != 8 {
		t.Fatal("invalid speed")
	}
}
