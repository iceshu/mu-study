package game

import (
	"context"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestFarmGrowthAndCraft(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	r := w.content.Farm
	now := time.Unix(1800000000, 0)
	e := &Entity{Gold: 20000}
	f := store.Farm{Count: 6}
	run := func(action string, seed int, want bool) {
		t.Helper()
		msg, ok := w.farmAction(e, &f, farmRequest{Action: action, Seed: seed}, now)
		if ok != want {
			t.Fatalf("%s: %s", action, msg)
		}
	}
	run("buy", 2, false)
	run("plant", 1, false)
	run("buy", 1, true)
	run("plant", 1, true)
	if e.Gold != 19970 || e.ach.Garden.Seeds[0] != 0 || f.Plots[0].Ready != now.Unix()+180 {
		t.Fatal(e.Gold, f)
	}
	run("water", 0, true)
	run("water", 0, false)
	now = now.Add(134 * time.Second)
	run("harvest", 0, false)
	now = now.Add(time.Second)
	run("harvest", 0, true)
	run("harvest", 0, false)
	if e.ach.Garden.Herbs != 3 || e.ach.Garden.Harvests != 1 {
		t.Fatal(e.ach.Garden)
	}
	run("potion", 0, true)
	if e.Inv[0].TplID != 101 || e.ach.Garden.Herbs != 1 {
		t.Fatal(e.Inv[0])
	}
	run("food", 0, false)
	e.ach.Garden.Herbs = 16
	run("food", 0, true)
	run("food", 0, false)
	if e.ach.Garden.Herbs != 8 || r.foodMultiplier(e, now, 2) != 2.2 || r.foodMultiplier(e, now.Add(600*time.Second), 2) != 2 {
		t.Fatal("food duration or stacking")
	}
	e.ach.Garden.Harvests = r.Levelup
	run("buy", 2, true)
	for i := 0; i < 6; i++ {
		run("expand", 0, true)
	}
	run("expand", 0, false)
	if f.Count != 12 || e.Gold != 7905 {
		t.Fatal(f, e.Gold)
	}
}

func TestFarmFriendTheft(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	b, reopen := friendFixture(t, 2)
	now := time.Date(2026, 3, 1, 15, 59, 59, 0, time.UTC)
	owner := &Entity{AccountID: 1, Name: "user1", Kind: "player", Gold: 600}
	visitor := &Entity{AccountID: 2, Name: "user2", Kind: "player"}
	run := func(e *Entity, q farmRequest, want bool) {
		t.Helper()
		reply, ok := w.farmReply(b, e, q, now)
		if ok != want {
			t.Fatal(q, reply)
		}
	}
	for i := 0; i < 4; i++ {
		run(owner, farmRequest{Action: "buy", Seed: 1}, true)
		run(owner, farmRequest{Action: "plant", Plot: i, Seed: 1}, true)
	}
	now = now.Add(24 * time.Hour)
	q := farmRequest{Action: "steal", Peer: "user1"}
	run(visitor, q, false)
	b.action(1, "request", "user2", "", now)
	b.action(2, "accept", "user1", "", now)
	run(visitor, farmRequest{Action: "harvest", Peer: "user1"}, false)
	run(visitor, q, true)
	run(visitor, q, false)
	for i := 1; i <= 3; i++ {
		q.Plot = i
		run(visitor, q, i < 3)
	}
	b = reopen()
	saved, err := b.db.LoadPlayer(context.Background(), 2)
	if err != nil || saved.Achievements.Garden.Herbs != 3 || saved.Achievements.Garden.Taken != 3 {
		t.Fatal(saved.Achievements, err)
	}
	f, err := b.db.LoadFarm(1)
	if err != nil || f.Notice == "" || f.Plots[0].Thief != "user2" {
		t.Fatal(f, err)
	}
	now = now.Add(time.Second)
	run(visitor, q, true)
	run(owner, farmRequest{Action: "harvest"}, true)
	if owner.ach.Garden.Herbs != 2 || visitor.ach.Garden.Herbs != 4 {
		t.Fatal("yield conservation")
	}
}
