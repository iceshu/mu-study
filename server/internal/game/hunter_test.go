package game

import (
	"encoding/json"
	"os"
	"testing"
	"time"
)

func TestHunterRanksAndHunts(t *testing.T) {
	w := codexWorld(t)
	e := &Entity{Kind: "player", ID: 1, Class: 1, Level: 1}
	w.recompute(e, true)
	now := time.Date(2026, 5, 3, 23, 59, 59, 0, shanghai)
	for i, id := range []int{1, 40, 40} {
		mob := &Entity{Kind: "monster", ID: int64(i + 2), TplID: id}
		w.killMonster(mob, e, now)
		w.killMonster(mob, e, now)
	}
	if e.hunter.Kills != 2 {
		t.Fatal(e.hunter)
	}
	e.bounty.Points = 80
	claim := hunterRequest{Action: "claim", Week: e.hunter.Week, ID: 1}
	early := claim
	early.ID = 2
	w.hunterAction(e, early, now)
	w.hunterAction(e, claim, now)
	w.hunterAction(e, claim, now)
	if e.hunter.Tokens != 10 || e.bounty.Points != 100 || w.hunterState(e, "")["rank"] != "白银猎人" {
		t.Fatal(e.hunter, e.bounty)
	}
	e.bounty.Points = 500
	if w.hunterState(e, "")["next"] != 0 || w.hunterState(e, "")["rank"] != "传奇猎人" {
		t.Fatal("rank cap")
	}
}

func TestHunterShopAndRollover(t *testing.T) {
	w := codexWorld(t)
	now := time.Date(2026, 5, 3, 23, 59, 59, 0, shanghai)
	e := &Entity{Kind: "player", Class: 1, Level: 1}
	for range 12 {
		w.hunterKill(e, now)
	}
	if e.hunter.Kills != 10 {
		t.Fatal(e.hunter)
	}
	for i := 1; i <= 3; i++ {
		w.hunterAction(e, hunterRequest{"claim", e.hunter.Week, i, 0}, now)
	}
	q := hunterRequest{"buy", e.hunter.Week, 3, 0}
	w.hunterAction(e, q, now)
	if e.hunter.Tokens != 60 {
		t.Fatal("rank bypass")
	}
	q.ID = 1
	w.hunterAction(e, q, now)
	saved := w.snapshotPlayer(e)
	e = &Entity{Kind: "player"}
	w.applyPlayerData(e, saved)
	w.hunterAction(e, q, now)
	if e.Inv[0].TplID != 201 || e.Inv[0].Count != 1 || e.hunter.Tokens != 50 || !e.hunter.Claimed[2] {
		t.Fatal(e.hunter, e.Inv[0])
	}
	for i := 1; i <= 3; i++ {
		q.Bought = i
		w.hunterAction(e, q, now)
	}
	if e.hunter.Bought[0] != 3 || e.hunter.Tokens != 30 {
		t.Fatal(e.hunter)
	}
	q.Bought = 0
	w.hunterAction(e, q, now.Add(time.Second))
	if e.hunter.Week == q.Week || e.hunter.Kills != 0 || e.hunter.Claimed[0] || e.hunter.Bought[0] != 0 || e.hunter.Tokens != 30 || e.bounty.Points != 100 {
		t.Fatal(e.hunter)
	}
}

func TestHunterFixture(t *testing.T) {
	path := os.Getenv("HUNTER_FIXTURE")
	if path == "" {
		t.Skip("optional Godot preview")
	}
	w := codexWorld(t)
	now := time.Date(2026, 5, 3, 12, 0, 0, 0, shanghai)
	e := &Entity{Kind: "player"}
	e.bounty.Points = 125
	e.hunter.Tokens = 25
	for range 6 {
		w.hunterKill(e, now)
	}
	w.hunterAction(e, hunterRequest{"claim", e.hunter.Week, 1, 0}, now)
	w.hunterAction(e, hunterRequest{"buy", e.hunter.Week, 1, 0}, now)
	data, err := json.Marshal(map[string]any{"hunter": w.hunterState(e, ""), "board": w.content.Bounty.state(e.bounty, "")})
	if err != nil {
		t.Fatal(err)
	}
	if err = os.WriteFile(path, data, 0644); err != nil {
		t.Fatal(err)
	}
}
