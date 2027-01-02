package game

import (
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestTeaVisitsAndPollen(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	b, reopen := friendFixture(t, 2)
	now := time.Date(2026, 3, 1, 15, 59, 59, 0, time.UTC)
	host := &Entity{AccountID: 1, Name: "user1", Gold: 3000, Kind: "player"}
	guest := &Entity{AccountID: 2, Name: "user2", Kind: "player"}
	run := func(e *Entity, action, peer string, want bool) {
		t.Helper()
		before := e.ach.Garden
		reply, ok := w.housingReply(b, e, proto.HousingRequest{Action: action, Peer: peer, ID: 1}, now)
		if ok != want || !want && before != e.ach.Garden {
			t.Fatal(action, reply)
		}
	}
	run(host, "buy", "", true)
	run(host, "serve", "", false)
	host.ach.Garden.Herbs = 6
	run(host, "serve", "", true)
	run(host, "serve", "", false)
	run(guest, "drink", "user1", false)
	b.action(1, "request", "user2", "", now)
	b.action(2, "accept", "user1", "", now)
	run(host, "drink", "", false)
	run(guest, "serve", "user1", false)
	run(guest, "drink", "user1", true)
	run(guest, "collect", "user1", false)
	b = reopen()
	run(guest, "drink", "user1", false)
	now = now.Add(time.Second)
	run(guest, "drink", "user1", true)
	run(host, "collect", "", true)
	run(host, "collect", "", false)
	f, err := b.db.LoadFarm(1)
	if err != nil || f.House.Tea != 1 || f.House.LastGuest != guest.Name || host.ach.Garden.Herbs != 3 || host.ach.Garden.Pollen != 2 || guest.ach.Garden.Pollen != 2 || guest.ach.Garden.Friendship != 4 {
		t.Fatal(f, err, host.ach.Garden, guest.ach.Garden)
	}
}

func TestDawnCrossAndSetRest(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	now := time.Unix(1800000000, 0)
	e := &Entity{Gold: 50000}
	f := store.Farm{Count: 6, House: store.House{Tier: 3, Placed: 63, Owned: 63}}
	g := &e.ach.Garden
	g.Seeds[3], g.Seeds[4] = 1, 1
	g.Harvests = w.content.Farm.Levelup * 2
	g.Pollen = 1
	run := func(action string, want bool) {
		t.Helper()
		before := *g
		msg, ok := w.farmAction(e, &f, farmRequest{Action: action, Seed: 6}, now)
		if ok != want || !ok && before != *g {
			t.Fatal(action, msg, *g)
		}
	}
	run("breed", false)
	g.Harvests += w.content.Farm.Levelup
	run("buy", false)
	g.Pollen = 0
	run("breed", false)
	g.Pollen = 1
	g.Seeds[4] = 0
	run("breed", false)
	g.Seeds[4] = 1
	run("breed", true)
	if g.Pollen != 0 || g.Seeds != [6]int{0, 0, 0, 0, 0, 2} {
		t.Fatal(g)
	}
	run("plant", true)
	r := w.content.Housing
	r.change(e, &f.House, proto.HousingRequest{Action: "rest"}, now)
	r.change(e, &f.House, proto.HousingRequest{Action: "remove", ID: 1}, now)
	if setBonus(&f.House) != 2 || r.restMultiplier(e, now, 1) != 1.16 {
		t.Fatal(g)
	}
	now = now.Add(2430 * time.Second)
	run("harvest", true)
	if g.Herbs != 90 {
		t.Fatal(g)
	}
}
