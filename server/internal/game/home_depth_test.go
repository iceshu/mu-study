package game

import (
	"mirserver/internal/proto"
	"mirserver/internal/store"
	"testing"
	"time"
)

func TestRoomCrosses(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	now := time.Unix(1800000000, 0)
	e := &Entity{Gold: 100}
	f := store.Farm{Count: 6, House: store.House{Tier: 3, Placed: 63}}
	g := &e.ach.Garden
	g.Seeds = [6]int{1, 2, 1}
	run := func(action string, id int, ok bool) {
		t.Helper()
		before, garden := f, *g
		msg, changed := w.farmAction(e, &f, farmRequest{Action: action, Seed: id}, now)
		if changed != ok || !ok && (before != f || garden != *g) {
			t.Fatal(action, id, msg, f, *g)
		}
	}
	run("breed", 4, false)
	g.Harvests = w.content.Farm.Levelup
	run("breed", 1, false)
	run("breed", 6, false)
	run("breed", 4, true)
	run("breed", 4, false)
	if g.Seeds != [6]int{0, 1, 1, 1, 0} {
		t.Fatal(g.Seeds)
	}
	run("plant", 4, true)
	if f.Plots[0].Ready != now.Unix()+540 || f.Plots[0].Extra != 2 {
		t.Fatal(f)
	}
	f.House.Placed = 0
	run("water", 0, true)
	now = now.Add(390 * time.Second)
	run("harvest", 0, true)
	if g.Herbs != 18 {
		t.Fatal(g)
	}
	g.Harvests = w.content.Farm.Levelup * 3
	run("buy", 4, false)
	run("buy", 5, false)
	f.House.Placed = 63
	f.House.Tier = 2
	if roomActive(&f.House, 4, 3) {
		t.Fatal("locked wing")
	}
	f.House.Tier = 3
	run("breed", 5, true)
	if g.Seeds != [6]int{0, 0, 0, 0, 2} {
		t.Fatal(g.Seeds)
	}
	f.House.Placed = 21
	run("plant", 5, true)
	if f.Plots[0].Extra != 0 || f.Plots[0].Ready != now.Unix()+1800 {
		t.Fatal(f)
	}
}

func TestFriendBookGreetings(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	b, reopen := friendFixture(t, 2)
	now := time.Date(2026, 3, 1, 15, 59, 59, 0, time.UTC)
	owner := &Entity{AccountID: 1, Name: "user1", Gold: 3000, Kind: "player"}
	visitor := &Entity{AccountID: 2, Name: "user2", Kind: "player"}
	if _, ok := w.housingReply(b, owner, proto.HousingRequest{Action: "buy", ID: 1}, now); !ok {
		t.Fatal("buy")
	}
	sign := func(peer string, id int, want bool) {
		t.Helper()
		reply, ok := w.housingReply(b, visitor, proto.HousingRequest{Action: "sign", Peer: peer, ID: id}, now)
		if ok != want {
			t.Fatal(reply)
		}
	}
	sign("user1", 1, false)
	b.action(1, "request", "user2", "", now)
	b.action(2, "accept", "user1", "", now)
	sign("", 1, false)
	sign("user1", 4, false)
	sign("user1", 2, true)
	sign("user1", 1, false)
	b = reopen()
	now = now.Add(time.Second)
	sign("user1", 3, true)
	f, err := b.db.LoadFarm(1)
	if err != nil || f.House.Book[0].Name != "user2" || f.House.Book[0].Text != greetings[2] || f.House.Book[1].Text != greetings[1] || f.House.Tier != 1 {
		t.Fatal(f, err)
	}
}
