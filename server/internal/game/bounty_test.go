package game

import (
	"encoding/json"
	"os"
	"testing"
	"time"
)

func TestBountyRotationAndCap(t *testing.T) {
	w := codexWorld(t)
	e := &Entity{Kind: "player"}
	now := time.Date(2026, 5, 3, 23, 59, 59, 0, shanghai)
	act := func(action string, id int) {
		w.bountyAction(e, bountyRequest{action, e.bounty.Date, e.bounty.Refresh, id}, now)
	}
	act("info", 0)
	initial := e.bounty
	act("accept", initial.Slots[0].ID)
	w.bountyEvent(e, "elite", 0, 1, now)
	pinned := e.bounty.Slots[0]
	b := &w.content.Bounty
	preview := b.state(e.bounty, "")["rows"].([]bountyRow)
	if preview[0].Next != nil {
		t.Fatal("accepted slot must stay pinned")
	}
	act("refresh", 0)
	refreshed := e.bounty
	for i, row := range b.state(refreshed, "")["rows"].([]bountyRow) {
		if row.Next != nil || (i > 0 && (preview[i].Next == nil || *preview[i].Next != row.BountyOffer)) {
			t.Fatalf("slot %d preview mismatch or refresh exhausted", i)
		}
	}
	if refreshed.Slots[0] != pinned || pinned.Count != 1 || refreshed.Slots[1] == initial.Slots[1] || refreshed.Refresh != 1 {
		t.Fatal(refreshed)
	}
	act("refresh", 0)
	act("accept", initial.Slots[1].ID)
	if e.bounty != refreshed {
		t.Fatal("refresh cap or stale offer")
	}
	act("accept", refreshed.Slots[1].ID)
	w.bountyEvent(e, "boss", 0, 1, now)
	act("accept", refreshed.Slots[2].ID)
	if acceptedBounties(e.bounty) != 2 || e.bounty.Slots[1].Count != 1 || e.bounty.Slots[2].Accepted {
		t.Fatal(e.bounty)
	}
	e.bounty.Points = 100
	now = now.Add(time.Second)
	act("accept", pinned.ID)
	if e.bounty.Date == initial.Date || e.bounty.Refresh != 0 || acceptedBounties(e.bounty) != 0 || e.bounty.Slots[0].ID == initial.Slots[0].ID || e.bounty.Points != 100 {
		t.Fatal(e.bounty)
	}
}

func TestBountyCompletionAndRewardOnce(t *testing.T) {
	w := codexWorld(t)
	e := &Entity{Kind: "player", Class: 1, Level: 1}
	now := time.Date(2026, 5, 3, 12, 0, 0, 0, shanghai)
	b := &w.content.Bounty
	b.rotate(&e.bounty, now)
	o := b.byID[e.bounty.Slots[2].ID]
	act := func(action string) { w.bountyAction(e, bountyRequest{action, e.bounty.Date, 0, o.ID}, now) }
	w.bountyEvent(e, "collect", o.Target, o.Goal, now)
	act("accept")
	w.bountyEvent(e, "collect", 0, o.Goal, now)
	act("claim")
	if e.Gold != 0 || e.bounty.Slots[2].Count != 0 {
		t.Fatal("early credit")
	}
	w.bountyEvent(e, "collect", o.Target, o.Goal+1, now)
	if e.bounty.Slots[2].Count != o.Goal {
		t.Fatal("completion")
	}
	act("claim")
	saved := w.snapshotPlayer(e)
	e = &Entity{Kind: "player"}
	w.applyPlayerData(e, saved)
	act("claim")
	if !e.bounty.Slots[2].Claimed || e.Gold != o.Gold || e.bounty.Points != o.Points {
		t.Fatal(e.Gold, e.bounty)
	}
}

func TestBountyFixture(t *testing.T) {
	path := os.Getenv("BOUNTY_FIXTURE")
	if path == "" {
		t.Skip("optional Godot preview")
	}
	w := codexWorld(t)
	b := &w.content.Bounty
	e := &Entity{Kind: "player"}
	now := time.Date(2026, 5, 3, 12, 0, 0, 0, shanghai)
	b.rotate(&e.bounty, now)
	e.bounty.Points = 145
	o := b.byID[e.bounty.Slots[2].ID]
	w.bountyAction(e, bountyRequest{"accept", e.bounty.Date, 0, o.ID}, now)
	w.bountyEvent(e, "collect", o.Target, o.Goal, now)
	data, err := json.Marshal(b.state(e.bounty, ""))
	if err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, data, 0644); err != nil {
		t.Fatal(err)
	}
}
