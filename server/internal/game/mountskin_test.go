package game

import (
	"sync/atomic"
	"testing"
)

func TestMountSkinCollection(t *testing.T) {
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	e := &Entity{ID: 1, Kind: "player", Class: 1, Level: 1, Name: "dyer"}
	w.entities[1] = e
	w.recompute(e, true)
	base := e.Def
	act := func(action string, id, fee int, ok bool) {
		t.Helper()
		if msg := w.mountAction(e, action, id, fee); (msg == "") != ok {
			t.Fatalf("%s %d: %q", action, id, msg)
		}
	}
	act("skin_equip", 1, 0, false)
	act("skin_unlock", 1, 3000, false)
	e.Gold = 15000
	act("skin_unlock", 1, 1, false)
	act("skin_unlock", 65, 3000, false)
	act("skin_unlock", 1, 3000, true)
	act("skin_unlock", 1, 3000, false)
	if e.Gold != 12000 || e.Def != base+1 || e.mounts.Dye != 0 {
		t.Fatal("unlock cost or passive")
	}
	act("skin_unlock", 3, 12000, true)
	act("skin_equip", 3, 0, true)
	if e.Def != base+3 || e.Gold != 0 || w.mountTint(e) != "" {
		t.Fatal("stack or on-foot tint")
	}
	var restored Entity
	w.applyPlayerData(&restored, w.snapshotPlayer(e))
	if restored.mounts != e.mounts || w.skinDefense(&restored) != 3 {
		t.Fatal("save")
	}
	e.mounts.Owned = 1
	act("equip", 1, 0, true)
	act("summon", 1, 0, true)
	speed, def := e.Speed, e.Def
	tint := func() string { return w.snapshots([]int64{1})[0].MountTint }
	if tint() != "bc78ff" {
		t.Fatal("spawn tint")
	}
	act("skin_equip", 1, 0, true)
	act("skin_equip", 2, 0, false)
	if tint() != "52d9ff" || e.Speed != speed || e.Def != def {
		t.Fatal("switch")
	}
	act("skin_equip", 0, 0, true)
	if tint() != "" || e.Def != def || e.riding != 1 {
		t.Fatal("reset")
	}
	w.content.MountSkins = nil
	if w.skinDefense(e) != 0 {
		t.Fatal("disabled")
	}
}
