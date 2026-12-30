package game

import (
	"context"
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestHousingBuyFurnitureRest(t *testing.T) {
	r := loadTestContent(t).Housing
	now := time.Unix(1800000000, 0)
	e := &Entity{Gold: 2999}
	var h store.House
	run := func(action string, id int, want bool) {
		t.Helper()
		before, gold := h, e.Gold
		msg, ok := r.change(e, &h, proto.HousingRequest{Action: action, ID: id}, now)
		if ok != want || !want && (h != before || gold != e.Gold) {
			t.Fatal(action, id, msg, h, e.Gold)
		}
	}
	run("buy", 1, false)
	run("rest", 0, false)
	e.Gold = 50000
	run("buy", 2, false)
	run("buy", 1, true)
	run("buy", 1, false)
	run("place", 7, false)
	run("place", 1, true)
	run("place", 1, false)
	run("place", 2, true)
	run("place", 3, false)
	run("remove", 1, true)
	run("remove", 1, false)
	run("place", 1, true)
	if e.Gold != 45900 || h.Placed != 3 {
		t.Fatal(e.Gold, h)
	}
	run("rest", 0, true)
	run("buy", 2, true)
	run("place", 3, true)
	run("rest", 0, false)
	if r.restMultiplier(e, now, 2) != 2.08 {
		t.Fatal("rest bonus must be fixed at activation")
	}
	now = now.Add(900 * time.Second)
	if r.restMultiplier(e, now, 2) != 2 {
		t.Fatal("expiry")
	}
	run("rest", 0, true)
	if r.restMultiplier(e, now, 2) != 2.14 {
		t.Fatal("new tier")
	}
	run("buy", 3, true)
	run("buy", 4, false)
}

func TestHousingVisit(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	b, reopen := friendFixture(t, 2)
	now := time.Now()
	owner := &Entity{AccountID: 1, Name: "user1", Kind: "player", Gold: 6000}
	visitor := &Entity{AccountID: 2, Name: "user2", Kind: "player"}
	for _, action := range []string{"buy", "place", "rest"} {
		if reply, ok := w.housingReply(b, owner, proto.HousingRequest{Action: action, ID: 1}, now); !ok {
			t.Fatal(reply)
		}
	}
	if _, ok := w.farmReply(b, owner, farmRequest{Action: "buy", Seed: 1}, now); !ok {
		t.Fatal("farm save")
	}
	q := proto.HousingRequest{Action: "info", Peer: "user1"}
	if reply, _ := w.housingReply(b, visitor, q, now); reply["house"] != nil {
		t.Fatal("stranger")
	}
	b.action(1, "request", "user2", "", now)
	b.action(2, "accept", "user1", "", now)
	b = reopen()
	saved, err := b.db.LoadPlayer(context.Background(), 1)
	if err != nil || saved.Gold != 2370 || saved.Achievements.Garden.RestUntil != now.Unix()+900 {
		t.Fatal(err, saved.Gold)
	}
	reply, _ := w.housingReply(b, visitor, q, now)
	if reply["house"] == nil || reply["house"].(*store.House).Placed != 1 {
		t.Fatal(reply)
	}
	q.Action = "remove"
	q.ID = 1
	if reply, changed := w.housingReply(b, visitor, q, now); changed || reply["house"] != nil {
		t.Fatal(reply)
	}
}
