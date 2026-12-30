package game

import (
	"sync/atomic"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestExpeditionDispatchClaimSlots(t *testing.T) {
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	e := &Entity{ID: 1, Kind: "player", Class: 1, Name: "scout", Level: 60}
	w.entities[1] = e
	w.recompute(e, true)
	act := func(action string, id, fee, serial int, ok bool) {
		t.Helper()
		before, gold := e.sprites, e.Gold
		msg := w.spriteAction(e, spriteRequest{action, id, fee, serial})
		if (msg == "") != ok || !ok && (before != e.sprites || gold != e.Gold) {
			t.Fatalf("%s slot=%d fee=%d revision=%d: %s", action, id, fee, serial, msg)
		}
	}
	act("dispatch", 0, 1, 0, false)
	act("dispatch", 1, 1, 0, false)
	act("dispatch", 1, 5, 0, false)
	e.sprites.Pets.Levels[0] = 1
	e.sprites.Pets.Active = 1
	act("dispatch", 1, 1, 0, false)
	e.sprites.Pets.Active = 0
	act("dispatch", 2, 1, 0, false)
	act("unlock_trip", 2, 6000, 0, false)
	e.Gold = 30000
	act("unlock_trip", 2, 1, 0, false)
	act("unlock_trip", 2, 6000, 0, true)
	act("unlock_trip", 2, 6000, 1, false)
	act("unlock_trip", 3, 18000, 0, true)
	if e.Gold != 6000 {
		t.Fatal(e.Gold)
	}
	act("dispatch", 1, 1, 0, true)
	act("dispatch", 2, 1, 1, false)
	act("pet_follow", 1, 0, 0, false)
	act("claim_trip", 1, 0, 1, false)
	var restored Entity
	w.applyPlayerData(&restored, w.snapshotPlayer(e))
	if restored.sprites.Expeditions != e.sprites.Expeditions {
		t.Fatal("lost trips")
	}
	trip := &e.sprites.Expeditions[0]
	if trip.Ready < time.Now().Unix()+898 {
		t.Fatal("deadline")
	}
	w.content.Expedition[0].Gold = 1
	trip.Ready = time.Now().Unix()
	e.sprites.Essence = essenceCap
	act("claim_trip", 1, 0, 1, false)
	e.sprites.Essence = 0
	e.AccountID = 1
	w.players = failingBagStore{store.NewMemory()}
	act("claim_trip", 1, 0, 1, false)
	w.players = nil
	act("claim_trip", 1, 0, 1, true)
	act("claim_trip", 1, 0, 1, false)
	act("dispatch", 1, 1, 0, false)
	if e.Gold != 6350 || e.sprites.Essence != 1 || e.away(1) {
		t.Fatal("reward snapshot or release")
	}
	e.merc = store.Mercenary{Tier: 1, Level: 1, Paid: dailyDate(time.Now())}
	act("dispatch", 2, 5, 1, true)
	if w.activeMerc(e, time.Now()) != 0 || w.mercAction(e, "dismiss", 1, 0, time.Now()) == "" {
		t.Fatal("merc busy")
	}
	e.sprites.Expeditions[1].Ready = time.Now().Unix()
	act("claim_trip", 2, 0, 2, true)
	if w.activeMerc(e, time.Now()) != 1 || !e.sprites.Expeditions[1].Unlocked {
		t.Fatal("merc or slot not released")
	}
}
