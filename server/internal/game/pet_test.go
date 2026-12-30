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
	base := e.Def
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
	var restored Entity
	w.applyPlayerData(&restored, w.snapshotPlayer(e))
	if restored.sprites.Pets != e.sprites.Pets {
		t.Fatal("pet snapshot")
	}
	act("pet_rest", 1, 0, 0, true)
	if e.Def != base+7 || e.sprites.Pets.Active != 0 {
		t.Fatal("collection must stay active without follower")
	}
}
