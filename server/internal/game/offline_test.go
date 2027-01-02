package game

import (
	"context"
	"testing"
	"time"

	"mirserver/internal/account"
	"mirserver/internal/net"
	"mirserver/internal/store"
)

func TestOfflineEarnings(t *testing.T) {
	now := time.Unix(2_000_000, 0)
	for _, tc := range []struct {
		seconds, level int
		want           store.OfflineEarnings
	}{
		{2_000_000, 10, store.OfflineEarnings{}}, // no previous checkpoint
		{-60, 10, store.OfflineEarnings{}},
		{599, 10, store.OfflineEarnings{}},
		{659, 1, store.OfflineEarnings{Minutes: 10, Exp: 80, Gold: 400}},
		{3600, 10, store.OfflineEarnings{Minutes: 60, Exp: 13440, Gold: 13200}},
		{24 * 3600, 10, store.OfflineEarnings{Minutes: 720, Exp: 161280, Gold: 158400, Capped: true}},
	} {
		if got := offlineEarnings(now.Unix()-int64(tc.seconds), now, tc.level); got != tc.want {
			t.Errorf("%+v: got %+v", tc, got)
		}
	}
}

func TestOfflineSingleOwnerAcrossWorlds(t *testing.T) {
	ctx := context.Background()
	db := store.NewMemory()
	accounts := account.NewService(db)
	if res, err := accounts.Register(ctx, "offlineHero", "testOnly123", 1); err != nil || !res.OK {
		t.Fatalf("register: %v %v", res.Msg, err)
	}
	res, err := accounts.Login(ctx, "offlineHero", "testOnly123")
	if err != nil || !res.OK {
		t.Fatalf("login: %v %v", res.Msg, err)
	}
	if err := db.SavePlayer(ctx, store.PlayerData{AccountID: res.AccountID, Level: 1, LastSeen: time.Now().Add(-time.Hour).Unix()}); err != nil {
		t.Fatal(err)
	}
	r := newTestRealm(t)
	first, second := r.World("lorencia"), r.World("newbie")
	sess := &net.Session{}
	enter := func(world *World, want bool) {
		callWorld(t, world, func(w *World) error {
			w.accounts, w.players = accounts, db
			w.handleEnter(sess, 1, res.Token)
			e := w.playerBySession(sess.ID())
			if (e != nil) != want || (e != nil && e.pendingOffline.Minutes != 60) {
				t.Errorf("enter %s: want ownership %v with 60 minutes", w.mapID, want)
			}
			return nil
		})
	}
	enter(first, true)
	enter(second, false)
	callWorld(t, first, func(w *World) error { w.handleLeave(sess.ID()); return nil })
	enter(second, true)
}

func TestOfflineSQLiteAccumulateAndClaimOnce(t *testing.T) {
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, t.TempDir()+"/offline.db")
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	a, err := db.Create(ctx, "hero", "test", 1)
	if err != nil {
		t.Fatal(err)
	}
	w := newLorenciaWorld(t)
	w.UseStore(db)
	now := time.Now().Truncate(time.Second)
	data := store.PlayerData{AccountID: a.ID, Level: 1, Gold: 5, LastSeen: now.Add(-15 * time.Hour).Unix()}
	if err := db.SavePlayer(ctx, data); err != nil {
		t.Fatal(err)
	}
	login := func(at time.Time, wantMinutes int) *Entity {
		e := &Entity{AccountID: a.ID}
		if loaded, err := w.loadPlayerInto(e); err != nil || !loaded {
			t.Fatalf("load: %v", err)
		}
		previous := e.pendingOffline.Minutes
		if err := w.bankOffline(e, at); err != nil {
			t.Fatal(err)
		}
		summary := offlineSummary(e.pendingOffline, previous)
		if summary.SessionMinutes != wantMinutes || summary.Capped != e.pendingOffline.Capped || summary.Minutes != previous+wantMinutes {
			t.Fatalf("unexpected login summary: %+v", summary)
		}
		return e
	}
	e := login(now, 720)
	if e.pendingOffline.Minutes != 720 || !e.pendingOffline.Capped {
		t.Fatal(e.pendingOffline)
	}
	e.Level = 2
	w.savePlayer(e) // logout without claim; new rates apply only to the next absence
	e = login(now.Add(time.Hour+30*time.Second), 60)
	want := store.OfflineEarnings{Minutes: 780, Exp: 7680, Gold: 32400, Capped: true}
	if e.pendingOffline != want {
		t.Fatalf("bank %+v, want %+v", e.pendingOffline, want)
	}
	e = login(now.Add(time.Hour+time.Minute), 0)
	if e.pendingOffline != want {
		t.Fatal("quick reconnect changed bank")
	}
	if !w.claimOffline(e).OK || w.claimOffline(e).OK {
		t.Fatal("claim must succeed exactly once")
	}
	row, err := db.LoadPlayer(ctx, a.ID)
	if err != nil || row.Gold != 32405 || row.Level <= 2 || row.Pending != (store.OfflineEarnings{}) || row.LastSeen == 0 {
		t.Fatalf("saved %+v: %v", row, err)
	}
	if w.claimOffline(login(time.Now(), 0)).OK {
		t.Fatal("claim replay after reload")
	}
	if err := db.Close(); err != nil {
		t.Fatal(err)
	}
	e.pendingOffline = want
	level, gold, exp := e.Level, e.Gold, e.Exp
	if w.claimOffline(e).OK || e.Level != level || e.Exp != exp || e.Gold != gold || e.pendingOffline != want {
		t.Fatal("failed write published state")
	}
}
