package game

import (
	"context"
	"testing"
	"time"
)

func TestFarmHelpPoints(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	w.content.FarmHelp.Limit = 2
	b, reopen := friendFixture(t, 3)
	now := time.Date(2026, 3, 1, 15, 59, 59, 0, time.UTC)
	owner := &Entity{AccountID: 1, Name: "user1", Kind: "player"}
	guest := &Entity{AccountID: 2, Name: "user2", Kind: "player"}
	other := &Entity{AccountID: 3, Name: "user3", Kind: "player"}
	run := func(e *Entity, action, peer string, plot int, want bool) map[string]any {
		t.Helper()
		reply, ok := w.farmReply(b, e, farmRequest{Action: action, Peer: peer, Plot: plot, Seed: 1}, now)
		if ok != want {
			t.Fatalf("%s %s %d: %v", action, peer, plot, reply)
		}
		return reply
	}
	owner.ach.Garden.Seeds[0] = 4
	for i := 0; i < 4; i++ {
		run(owner, "plant", "", i, true)
	}
	run(owner, "water", "", 0, true)
	run(guest, "help", "user1", 0, false)
	run(owner, "help", "", 0, false)
	for _, e := range []*Entity{guest, other} {
		b.action(1, "request", e.Name, "", now)
		b.action(e.AccountID, "accept", "user1", "", now)
	}
	run(guest, "help", "user1", 5, false)
	run(guest, "help", "user1", 0, true)
	run(other, "help", "user1", 0, false)
	run(guest, "help", "user1", 0, false)
	run(guest, "exchange", "", 0, false)
	reply := run(guest, "help", "user1", 1, true)
	if reply["helpLeft"] != 0 || reply["friendship"] != 4 {
		t.Fatal(reply)
	}
	run(guest, "help", "user1", 2, false)
	b = reopen()
	f, err := b.db.LoadFarm(1)
	if err != nil || f.Plots[0].Ready != now.Unix()+108 || f.Plots[0].Helper != "user2" || f.Notice == "" {
		t.Fatal(f, err)
	}
	saved, err := b.db.LoadPlayer(context.Background(), 2)
	if err != nil || saved.Achievements.Garden.Friendship != 4 || saved.Achievements.Garden.Helped != 2 {
		t.Fatal(saved.Achievements, err)
	}
	now = now.Add(time.Second)
	run(guest, "help", "user1", 2, true)
	reply = run(guest, "exchange", "user1", 0, true)
	if reply["friendship"] != 0 || reply["herbs"] != 5 || reply["helpLeft"] != 1 {
		t.Fatal(reply)
	}
	run(guest, "exchange", "", 0, false)
	now = now.Add(time.Hour)
	run(guest, "help", "user1", 3, false)
	saved, err = b.db.LoadPlayer(context.Background(), 2)
	if err != nil || saved.Achievements.Garden.Friendship != 0 || saved.Achievements.Garden.Herbs != 5 {
		t.Fatal(saved.Achievements, err)
	}
}
