package game

import (
	"context"
	"os"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestArenaSeason(t *testing.T) {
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
	for _, name := range []string{"Alpha", "Bravo", "Charlie", "Delta", "Echo"} {
		p, err := db.Create(ctx, name, "hash", 1)
		if err != nil {
			t.Fatal(err)
		}
		ids = append(ids, p.ID)
		if err := db.ArenaSnapshot(store.PlayerData{AccountID: p.ID, Name: name}, "2027-01-01"); err != nil {
			t.Fatal(err)
		}
	}
	play := func(i, delta int, at time.Time) {
		t.Helper()
		d, err := db.ArenaScore(ids[i], ids[4], func(int, int) int { return delta }, ladderSeason(at), nil, true)
		if err != nil || d != delta {
			t.Fatal(d, err)
		}
	}
	play(0, -8, now)
	if b := w.arenaSeasonBoard(ids[0], now); len(b["top"].([]arenaPlace)) != 0 || b["me"].(arenaPlace).Points != -8 {
		t.Fatal(b)
	}
	for i, d := range []int{20, 16, 12, 8} {
		play(i, d, now)
	}
	b := w.arenaSeasonBoard(ids[3], now)
	if b["serverNow"] != now.Unix() || b["until"] != next.Unix() {
		t.Fatal("season countdown must expire at Shanghai month boundary", b)
	}
	top := b["top"].([]arenaPlace)
	if b["month"] != "2027-01" || len(top) != 3 || top[0].Name != "Bravo" || top[1].Name != "Alpha" || top[2].Points != 12 || b["me"].(arenaPlace).Rank != 4 {
		t.Fatal(b)
	}
	if w.arenaSeasonBoard(ids[4], now)["me"].(arenaPlace).Points != 0 {
		t.Fatal("defense counted")
	}
	play(3, -8, next)
	r.settleArenaSeason(next)
	play(3, 20, now)
	r.settleArenaSeason(next.Add(time.Hour))
	if len(w.arenaSeasonBoard(ids[3], now)["top"].([]arenaPlace)) != 0 || w.arenaSeasonBoard(ids[3], next)["me"].(arenaPlace).Points != -8 {
		t.Fatal("month fence or reset")
	}
	r.settleArenaSeason(next.AddDate(0, 1, 0))
	for i, gold := range []int{60000, 100000, 30000, 0, 0} {
		m, err := db.ListMails(ctx, ids[i], 10)
		if err != nil {
			t.Fatal(err)
		}
		if gold == 0 && len(m) == 0 {
			continue
		}
		if len(m) != 1 || len(m[0].Attachments) != 1 || m[0].Attachments[0].Gold != gold {
			t.Fatal(i, m)
		}
	}
}

func TestArenaSeasonConfig(t *testing.T) {
	c := &Content{Arena: ArenaConfig{Band: 10}}
	path := t.TempDir() + "/arenaseason.yaml"
	if err := c.loadArenaSeason(path); err != nil || len(c.ArenaSeason) != 0 {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte("gold: [1, 2, 3]\n"), 0600); err != nil {
		t.Fatal(err)
	}
	if c.loadArenaSeason(path) == nil {
		t.Fatal("ascending rewards accepted")
	}
}
