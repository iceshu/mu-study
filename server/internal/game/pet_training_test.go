package game

import (
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestPetBreedingAndBooks(t *testing.T) {
	w, e, now := petFixture(t)
	p := &e.sprites.Pets
	*p = store.Pets{Active: 1, Levels: [4]int{4, 5, 3}, Eggs: 4, Skills: [4]int{0, petFang}}
	w.recompute(e, true)
	attack, def := e.Atk, e.Def
	act := func(action string, id int, ok bool) {
		t.Helper()
		q := spriteRequest{action, 1, id, p.Serial}
		before, gold := *p, e.Gold
		if msg := w.spriteActionAt(e, q, now); (msg == "") != ok || !ok && (before != *p || gold != e.Gold) {
			t.Fatalf("%+v: %s", q, msg)
		}
		after, paid := *p, e.Gold
		if ok && (w.spriteActionAt(e, q, now) == "" || after != *p || paid != e.Gold) {
			t.Fatal("request replay", q)
		}
	}
	for _, id := range []int{-1, 1, 3, 4, 5} {
		act("pet_breed", id, false)
	}
	e.sprites.Expeditions[0].Agent = 2
	act("pet_breed", 2, false)
	e.sprites.Expeditions[0].Agent = 0
	act("pet_breed", 2, true)
	if p.Eggs != 3 || p.Lineage[0] != 1 || p.Skills[0] != petFang || e.Atk != attack+8 {
		t.Fatal(*p, e.Atk)
	}
	act("pet_buy", 2, false)
	e.Gold = 12000
	e.AccountID = 1
	w.players = failingBagStore{}
	act("pet_buy", 2, false)
	w.players = nil
	act("pet_buy", 4, false)
	act("pet_learn", 2, false)
	act("pet_buy", 2, true)
	act("pet_learn", 2, true)
	if p.Books[1] != 0 || e.Gold != 6000 || e.Def != def+6 || e.Atk != attack+2 {
		t.Fatal(*p)
	}
	act("pet_buy", 3, true)
	act("pet_learn", 3, true)
	act("pet_breed", 2, true)
	act("pet_breed", 2, true)
	act("pet_breed", 2, false)
	if _, _, heal := w.petPower(e); heal != 26 || e.Def != def || p.Eggs != 1 || p.Skills[0] != petSpring {
		t.Fatal(heal, *p)
	}
	var restored Entity
	w.applyPlayerData(&restored, w.snapshotPlayer(e))
	if restored.sprites.Pets != *p {
		t.Fatal("training lost on reload")
	}
}

func TestPetLadderAuthority(t *testing.T) {
	w, e, now := petFixture(t)
	e.AccountID = 1
	b := newRankBoard()
	w.realm = &Realm{ranks: b}
	p := &e.sprites.Pets
	*p = store.Pets{Active: 1, Levels: [4]int{10}, Lineage: [4]int{3}, Skills: [4]int{petFang}}
	me := makePetFighter(1, e.Name, e.sprites)
	rival := petFighter{account: 2, Name: "rival", ID: 2, Level: 1}
	b.pets, b.petRanks = petLadder([]rankCandidate{{Pet: me}})
	if r, _, _ := w.petMatch(e); r.ID != 0 {
		t.Fatal("self match")
	}
	b.pets, b.petRanks = petLadder([]rankCandidate{{Pet: rival}, {}, {Pet: me}})
	if r, rank, top := w.petMatch(e); rank != 1 || r != rival || len(top) != 2 {
		t.Fatal(r, rank, top)
	}
	req := func() spriteRequest {
		return spriteRequest{"pet_duel", 1, w.petTrainingState(e, now)["ticket"].(int), p.Serial}
	}
	forged := req()
	forged.Fee++
	if w.spriteActionAt(e, forged, now) == "" || p.Serial != 0 {
		t.Fatal("forged ticket")
	}
	for i := 0; i < 5; i++ {
		q := req()
		if msg := w.spriteActionAt(e, q, now); msg != "" || w.spriteActionAt(e, q, now) == "" {
			t.Fatal(i, msg)
		}
	}
	stale := req()
	if w.spriteActionAt(e, stale, now) == "" || p.Ladder.Points != 120 || p.Ladder.Used != 5 || p.Ladder.Replay == "" || p.Books[0]+p.Books[1]+p.Books[2] != 5 {
		t.Fatal(*p)
	}
	now = now.Add(24 * time.Hour)
	if w.spriteActionAt(e, stale, now) == "" {
		t.Fatal("expired matchup")
	}
	p.Levels[0], p.Skills[0], p.Lineage[0] = 1, 0, 0
	b.pets[1] = me
	b.pets[1].account = 2
	if msg := w.spriteActionAt(e, req(), now); msg != "" || p.Ladder.Points != 112 || p.Ladder.Used != 1 {
		t.Fatal(msg, *p)
	}
}
