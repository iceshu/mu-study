package game

import (
	"sync/atomic"
	"testing"
)

func TestSpriteLifecycle(t *testing.T) {
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	e := &Entity{ID: 1, Kind: "player", Class: 1, Level: 60, Name: "keeper"}
	w.entities[1] = e
	w.recompute(e, true)
	action := func(a string, id, fee, lv int, ok bool) {
		t.Helper()
		msg := w.spriteAction(e, spriteRequest{a, id, fee, lv})
		if (msg == "") != ok {
			t.Fatalf("%s %d lv%d: %q", a, id, lv, msg)
		}
	}
	for i := 1; i <= 4; i++ {
		action("unlock", i, 3000, 0, false)
		action("activate", i, 0, 0, false)
	}
	e.Gold = 200000
	e.tower.Best = 5
	e.ach.Rank = 20
	e.ach.Unlocked = 4
	action("unlock", 1, 1, 0, false)
	for i := 1; i <= 4; i++ {
		action("unlock", i, 3000, 0, true)
		action("unlock", i, 3000, 0, false)
	}
	atk, def := e.Atk, e.Def
	action("activate", 1, 0, 0, true)
	action("gems", 1, 1, 1, false)
	e.Inv[0] = Item{TplID: tplBless, Count: 1}
	action("gems", 1, 1, 1, true)
	action("gold", 1, 500, 1, false)
	for lv := 2; lv < 20; lv++ {
		action("gold", 1, 500*lv, lv, true)
	}
	action("gold", 1, 10000, 20, false)
	if e.Gold != 102500 || e.Inv[0].Count != 0 || e.Atk != atk+atk*22/100 || e.sprites.Levels[0] != 20 {
		t.Fatal("feed costs or atk", e.Gold, e.Atk, atk)
	}
	action("activate", 2, 0, 0, true)
	if e.Atk != atk || e.Def != def+def*4/100 {
		t.Fatal("def or stacking")
	}
	action("activate", 3, 0, 0, true)
	w.grantExp(e, 100)
	if e.Exp != 106 || e.Def != def {
		t.Fatal("xp or defense")
	}
	w.drops[10] = &Drop{ID: 10, X: 3, Count: 1}
	if ok, _, _, _, _, _ := w.tryPickUp(e, 10); ok {
		t.Fatal("range without pickup sprite")
	}
	action("activate", 4, 0, 0, true)
	if ok, _, _, _, _, _ := w.tryPickUp(e, 10); !ok {
		t.Fatal("pickup bonus")
	}
	var restored Entity
	w.applyPlayerData(&restored, w.snapshotPlayer(e))
	if restored.sprites != e.sprites || w.snapshots([]int64{1})[0].Sprite != 4 {
		t.Fatal("save/AOI")
	}
}
