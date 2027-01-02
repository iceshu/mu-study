package game

import (
	"mirserver/internal/store"
	"sync/atomic"
	"testing"
	"time"
)

func TestWorkshopLoop(t *testing.T) {
	w := newWorld("lorencia", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	now := time.Date(2026, 1, 2, 15, 50, 0, 0, time.UTC)
	e := &Entity{Kind: "player", AccountID: 1, X: 49, Y: 58}
	other := *e
	q := miningRequest{Action: "mine", ID: 10}
	for i := 0; i < 8; i++ {
		w.mine(e, q, now)
		now = now.Add(23 * time.Second)
		w.mine(&other, q, now.Add(-time.Nanosecond))
		if other.ach.Mining.Wear != 0 || w.miningNodes(e, now.Add(-time.Nanosecond))[3]["wait"] != int64(1) {
			t.Fatal("early respawn")
		}
	}
	w.mine(e, q, now)
	a := &e.ach
	if a.Garden.Herbs != 16 || a.Mining.Used != 8 || a.Mining.Mined != 0 || a.Workshop.Progress != [3]int{3, 0, 0} {
		t.Fatal("gather limits", a.Mining, a.Workshop)
	}
	repair := miningRequest{Action: "repair"}
	e.Gold = 399
	w.mine(e, repair, now)
	if a.Mining.Wear != 8 || e.Gold != 399 {
		t.Fatal("unpaid repair")
	}
	e.Gold = 400
	w.players = failingBagStore{store.NewMemory()}
	w.mine(e, repair, now)
	w.claimJob(e, 1, now)
	if e.Gold != 400 || a.Mining.Wear != 8 || a.Workshop.Claimed[0] || a.Garden.Herbs != 16 {
		t.Fatal("failed save")
	}
	w.players = nil
	w.mine(e, repair, now)
	if e.Gold != 0 || a.Mining.Wear != 0 {
		t.Fatal("repair")
	}
	w.claimJob(e, 1, now)
	w.claimJob(e, 1, now)
	w.claimJob(e, 2, now)
	if a.Garden.Herbs != 18 || a.Mining.Stock[0] != 0 {
		t.Fatal("claim replay or premature reward")
	}
	a.Mining.Stock[0] = 15
	v := &w.content.Craft.Recipes[0]
	v.Success = 0
	w.craft(e, v.ID, now)
	if a.Workshop.Progress[forgeJob] != 0 {
		t.Fatal("failed craft counted")
	}
	v.Success, v.Crit = 100, 100
	w.craft(e, v.ID, now)
	if a.Workshop.Progress[gearJob] != 1 {
		t.Fatal("crit counted twice")
	}
	w.craft(e, v.ID, now)
	w.claimJob(e, 2, now)
	w.claimJob(e, 2, now)
	if a.Mining.Stock[0] != 5 || a.Workshop.Progress[gearJob] != 2 {
		t.Fatal("forge objective")
	}
	next := now.Add(10 * time.Minute)
	w.claimJob(e, 3, next)
	if a.Mining.Stock[3] != 0 || workshopBoard(a, next)[0]["progress"] != 0 {
		t.Fatal("stale claim")
	}
}
