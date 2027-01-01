package game

import (
	"context"
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestDuel(t *testing.T) {
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, t.TempDir()+"/duel.db")
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	w := &World{content: loadTestContent(t), players: db, log: discardLog(), entities: map[int64]*Entity{}, bySession: map[string]int64{}}
	player := func(name string) *Entity {
		acc, err := db.Create(ctx, name, "test", 1)
		if err != nil {
			t.Fatal(err)
		}
		p := &Entity{Kind: "player", Name: name, AccountID: acc.ID, ID: acc.ID, Gold: 1500, HP: 7, MaxHP: 100, Level: 10, Exp: 17}
		w.entities[p.ID] = p
		w.bySession[name] = p.ID
		return p
	}
	a, b := player("alpha"), player("bravo")
	a.Atk, a.DmgMin = 200, 200
	now := time.Now()
	invite := func(gold int) {
		now = now.Add(time.Minute)
		w.duelAction(a, proto.DuelRequest{Action: "invite", Target: b.ID, Gold: gold}, now)
	}
	accept := func() proto.DuelRequest {
		if b.challenge == nil || a.challenge != b.challenge {
			t.Fatal("missing invitation")
		}
		return proto.DuelRequest{Action: "accept", Token: b.challenge.token, Gold: b.challenge.gold}
	}
	stake := w.content.Duel.Wager
	if stake != 1000 {
		t.Fatal(stake)
	}
	invite(-1)
	invite(stake - 1)
	if b.challenge != nil {
		t.Fatal("invalid stake")
	}
	invite(stake)
	q := accept()
	w.duelAction(a, q, now)
	q.Gold = 0
	w.duelAction(b, q, now)
	q = accept()
	q.Action = "cancel"
	w.duelAction(b, q, now)
	if b.challenge != nil || a.challenge != nil {
		t.Fatal("cancel")
	}
	invite(stake)
	stale := accept()
	w.tickDuels(now.Add(time.Minute))
	if a.challenge != nil {
		t.Fatal("expiry")
	}
	invite(stake)
	w.duelAction(b, stale, now)
	b.Gold = 0
	w.duelAction(b, accept(), now)
	b.Gold = 1500
	invite(stake)
	b.X = 4
	w.duelAction(b, accept(), now)
	b.X = 0
	if a.Gold != 1500 || a.duelWins != 0 || b.duelLosses != 0 {
		t.Fatal("invalid duel settled")
	}
	for i, gold := range []int{0, stake} {
		invite(gold)
		q = accept()
		w.duelAction(b, q, now)
		w.duelAction(b, q, now)
		if a.challenge != nil || b.challenge != nil || a.duelWins != i+1 || b.duelLosses != i+1 || a.Gold != 1500+gold || b.Gold != 1500-gold {
			t.Fatal("settlement", a.duelWins, b.duelLosses, a.Gold, b.Gold)
		}
		viewer := &Entity{ID: 99, AccountID: 99, Kind: "player"}
		view := w.spectate(viewer, b, now)
		if view.Phase != "watch" || view.Fighter != b.Name || view.Winner != a.Name || view.Gold != 0 || view.Token != 0 || len(view.Rounds) < 2 || view.Rounds[len(view.Rounds)-1][0] != 0 {
			t.Fatal("bad spectator view", view)
		}
		if w.spectate(viewer, a, now.Add(time.Minute)).Phase != "closed" {
			t.Fatal("expired replay")
		}
		viewer.X = 4
		if w.spectate(viewer, b, now).Phase != "closed" {
			t.Fatal("remote spectator")
		}
		for _, p := range []*Entity{a, b} {
			if p.HP != 7 || p.Dead || p.Exp != 17 || p.PKCount != 0 {
				t.Fatal("death or PK side effects")
			}
			loaded := &Entity{AccountID: p.AccountID}
			if ok, err := w.loadPlayerInto(loaded); err != nil || !ok || loaded.duelWins != p.duelWins || loaded.duelLosses != p.duelLosses || loaded.Gold != p.Gold {
				t.Fatal("record", err)
			}
		}
	}
	// Force a failed write; no in-memory result should escape either.
	b.Gold = stake
	invite(stake)
	q = accept()
	if err := db.Close(); err != nil {
		t.Fatal(err)
	}
	w.duelAction(b, q, now)
	if a.challenge != nil || b.challenge != nil || a.duelWins != 2 || b.duelLosses != 2 || a.Gold != 1500+stake || b.Gold != stake {
		t.Fatal("failed settlement changed live state")
	}
}
