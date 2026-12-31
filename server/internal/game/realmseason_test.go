package game

import (
	"context"
	"os"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestRealmSeasonConfig(t *testing.T) {
	path := t.TempDir() + "/realmseason.yaml"
	var c Content
	if err := c.loadRealmSeason(path); err != nil || len(c.RealmSeason) != 0 {
		t.Fatal("missing config should disable the board", err)
	}
	for _, tc := range []struct {
		count int
		gold  string
	}{
		{0, "[10, 9, 8]"}, {4, "[10, 9]"}, {4, "[10, 0, 8]"},
		{4, "[10, 11, 8]"}, {4, "[1000001, 9, 8]"},
	} {
		c.Secret.Tiers = make([]secretTier, tc.count)
		if err := os.WriteFile(path, []byte("gold: "+tc.gold), 0600); err != nil {
			t.Fatal(err)
		}
		if c.loadRealmSeason(path) == nil {
			t.Fatal("accepted missing realm or invalid gold", tc)
		}
	}
}

func TestRealmSeasonClearOnly(t *testing.T) {
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, t.TempDir()+"/clear.db")
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	a, err := db.Create(ctx, "runner", "test", 1)
	if err != nil {
		t.Fatal(err)
	}
	w := &World{content: loadTestContent(t), players: db, log: discardLog()}
	e := &Entity{ID: 1, Kind: "player", Name: "runner", AccountID: a.ID, Level: 30}
	w.entities = map[int64]*Entity{1: e}
	c := w.content.Secret
	// Cross a month boundary within the same weekly record.
	next := time.Date(2027, 3, 31, 16, 0, 0, 0, time.UTC)
	e.secretWeek(next)
	e.secret.Best = 3
	w.secret = &secretRun{cfg: c, tier: c.Tiers[1], level: 2, left: 2, end: next.Add(time.Minute)}
	w.secretKill(e, next.Add(-time.Second))
	w.secretKill(e, w.secret.end)
	if w.realmSeasonBoard(a.ID, next.Add(-time.Second))["me"].(realmPlace).Rank != 0 || w.realmSeasonBoard(a.ID, next)["me"].(realmPlace).Rank != 0 {
		t.Fatal("partial or expired run ranked")
	}
	w.secretKill(e, next)
	if w.realmSeasonBoard(a.ID, next)["me"].(realmPlace).Tier != 2 || e.secret.Best != 3 {
		t.Fatal("clear month or weekly best mixed up")
	}
}

func TestRealmSeason(t *testing.T) {
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, t.TempDir()+"/season.db")
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	c := loadTestContent(t)
	w := &World{players: db, content: c, log: discardLog()}
	r := &Realm{players: db, content: c, log: discardLog()}
	next := time.Date(2027, 1, 31, 16, 0, 0, 0, time.UTC)
	now := next.Add(-time.Second)
	var ids []int64
	for i, name := range []string{"Alpha", "Bravo", "Charlie", "Delta"} {
		p, err := db.Create(ctx, name, "hash", 1)
		if err != nil {
			t.Fatal(err)
		}
		ids = append(ids, p.ID)
		w.recordRealmSeason(p.ID, []int{2, 3, 2, 1}[i], now)
	}
	w.recordRealmSeason(ids[2], 1, now)
	w.recordRealmSeason(ids[3], 4, now)
	board := w.realmSeasonBoard(ids[3], now)
	top := board["top"].([]realmPlace)
	if board["month"] != "2027-01" || len(top) != 3 || top[0].Name != "Bravo" || top[1].Name != "Alpha" || top[2].Tier != 2 || board["me"].(realmPlace).Rank != 4 {
		t.Fatal(board)
	}
	w.recordRealmSeason(ids[3], 1, next)
	r.settleRealmSeason(next)
	w.recordRealmSeason(ids[3], 3, now)
	r.settleRealmSeason(next.AddDate(0, 0, 4))
	if len(w.realmSeasonBoard(ids[3], now)["top"].([]realmPlace)) != 0 || w.realmSeasonBoard(ids[3], next)["me"].(realmPlace).Tier != 1 {
		t.Fatal("month fence or reset")
	}
	for i, gold := range []int{60000, 100000, 30000, 0} {
		mails, err := db.ListMails(ctx, ids[i], 10)
		if err != nil {
			t.Fatal(err)
		}
		if gold == 0 && len(mails) == 0 {
			continue
		}
		if len(mails) != 1 || len(mails[0].Attachments) != 1 || mails[0].Attachments[0].Gold != gold {
			t.Fatal(i, mails)
		}
	}
}
