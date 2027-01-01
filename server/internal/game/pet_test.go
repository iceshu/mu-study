package game

import (
	"sync/atomic"
	"testing"
)

func TestPetCollection(t *testing.T) {
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	w.content.Pets.Chance = 100
	e := &Entity{ID: 1, Kind: "player", Class: 1, Level: 60, Name: "keeper"}
	w.entities[1] = e
	w.recompute(e, true)
	base, hp := e.Def, e.MaxHP
	act := func(action string, id, fee, lv int, ok bool) {
		t.Helper()
		before, gold := e.sprites, e.Gold
		msg := w.spriteAction(e, spriteRequest{action, id, fee, lv})
		if (msg == "") != ok || !ok && (before != e.sprites || gold != e.Gold) {
			t.Fatalf("%s %d lv%d: %q", action, id, lv, msg)
		}
	}
	act("pet_hatch", 1, 0, 0, false)
	w.dropPetEgg(e)
	w.dropPetEgg(e)
	act("pet_hatch", 5, 0, 0, false)
	act("pet_hatch", 1, 0, 0, true)
	act("pet_hatch", 1, 0, 0, false)
	act("pet_follow", 2, 0, 0, false)
	act("pet_feed", 1, 800, 1, false)
	e.Gold = 50000
	act("pet_feed", 1, 1, 1, false)
	act("pet_feed", 1, 800, 1, true)
	act("pet_feed", 1, 800, 1, false)
	for lv := 2; lv < 10; lv++ {
		act("pet_feed", 1, 800*lv, lv, true)
	}
	act("pet_feed", 1, 8000, 10, false)
	act("pet_hatch", 2, 0, 0, true)
	act("pet_follow", 1, 0, 0, true)
	if e.Gold != 14000 || e.sprites.Pets.Eggs != 0 || e.sprites.Pets.Active != 1 || e.Def != base+7 {
		t.Fatalf("pets %+v, gold %d defense delta %d", e.sprites.Pets, e.Gold, e.Def-base)
	}
	if e.MaxHP != hp+30 {
		t.Fatal("three passive skills", e.MaxHP-hp)
	}
	for id := 3; id <= 4; id++ {
		w.dropPetEgg(e)
		act("pet_hatch", id, 0, 0, true)
		if id == 3 && e.MaxHP != hp+30 {
			t.Fatal("premature completion")
		}
	}
	w.recompute(e, false)
	if e.MaxHP != hp+50 {
		t.Fatal("completion must apply exactly once")
	}
	var restored Entity
	w.applyPlayerData(&restored, w.snapshotPlayer(e))
	if restored.sprites.Pets != e.sprites.Pets {
		t.Fatal("pet snapshot")
	}
	act("pet_rest", 1, 0, 0, true)
	if e.Def != base+11 || e.sprites.Pets.Active != 0 {
		t.Fatal("collection must stay active without follower")
	}

	const batch = "pet_feed_gate"
	act(batch, 1, 0, 10, false)
	act(batch, 2, 800, 1, false)
	e.Gold = 4799
	act(batch, 2, 4800, 1, false)
	e.Gold = 16800
	act(batch, 2, 4800, 1, true)
	act(batch, 2, 4800, 1, false)
	act(batch, 2, 12000, 4, true)
	if e.Gold != 0 || e.sprites.Pets.Levels[1] != 7 || e.MaxHP != hp+65 || e.Def != base+13 {
		t.Fatal("batch cost or passive bonuses")
	}
	w.content.Pets.Cap = 9
	e.Gold = 12000
	act(batch, 2, 12000, 7, true)
	if e.Gold != 0 || e.sprites.Pets.Levels[1] != 9 || e.MaxHP != hp+65 {
		t.Fatal("batch must stop at configured cap")
	}
}
