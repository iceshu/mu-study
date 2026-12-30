package game

import (
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestHonorWarAndSiege(t *testing.T) {
	w, e := salvageFixture(t)
	now := time.Now()
	w.war = &guildWar{start: now, end: now.Add(time.Hour), score: map[int64]int{}}
	e.warGuild = 1
	foe := &Entity{warGuild: 2}
	w.notePlayerKill(e, e, now)
	w.notePlayerKill(e, foe, w.war.end)
	w.notePlayerKill(e, foe, now)
	if e.honor.Balance != 15 || !e.dirty {
		t.Fatal(e.honor)
	}
	w.war.cfg.Slots = 3
	w.notePlayerKill(e, foe, now)
	if e.honor.Balance != 40 || e.honor.Earned != 40 {
		t.Fatal(e.honor)
	}
}

func TestHonorRankTiers(t *testing.T) {
	w, e := salvageFixture(t)
	for total, tier := range map[int]int{0: 0, 99: 0, 100: 1, 299: 1, 300: 2, 800: 3, 2000: 4, 5000: 4} {
		e.honor.Earned = total
		if v := w.tryHonor(e, proto.HonorReq{Action: "view"}, time.Now()); !v.OK || v.Tier != tier {
			t.Fatalf("%d: %+v", total, v)
		}
	}
}

func TestHonorShopWeekly(t *testing.T) {
	w, e := salvageFixture(t)
	now := time.Date(2026, 1, 4, 15, 59, 59, 0, time.UTC)
	buy := func(id int) proto.HonorState { return w.tryHonor(e, proto.HonorReq{Action: "buy", ID: id}, now) }
	if buy(201).OK {
		t.Fatal("free purchase")
	}
	e.gainHonor(300)
	if buy(999).OK {
		t.Fatal("unknown offer")
	}
	for i := 1; i <= 5; i++ {
		if v := buy(201); !v.OK || v.Offers[0].Left != 5-i || v.Balance != 300-i*20 || v.Tier != 2 {
			t.Fatal(v)
		}
	}
	data := w.snapshotPlayer(e)
	e = &Entity{Kind: "player", AccountID: 1}
	w.applyPlayerData(e, data)
	if buy(201).OK || e.honor.Balance != 200 || e.Inv[0].Count != 5 || !buy(202).OK {
		t.Fatal(e.honor)
	}
	now = now.Add(time.Second)
	if v := buy(201); !v.OK || v.Offers[0].Left != 4 || v.Balance != 150 || v.Tier != 2 {
		t.Fatal(v)
	}
	w.players = failingBagStore{store.NewMemory()}
	if buy(201).OK || e.Inv[0].Count != 6 || e.honor.Balance != 150 || e.honor.Bought[201] != 1 {
		t.Fatal("failed save changed inventory, balance or quota")
	}
	w.players = store.NewMemory()
	for i := range e.Inv {
		e.Inv[i] = Item{TplID: 1, Count: 1}
	}
	if buy(201).OK || e.honor.Balance != 150 || e.honor.Bought[201] != 1 {
		t.Fatal("full bag charged")
	}
}
