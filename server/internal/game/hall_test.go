package game

import (
	"context"
	"encoding/json"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestHallMonday(t *testing.T) {
	boundary := time.Date(2027, 1, 3, 16, 0, 0, 0, time.UTC)
	if got := hallMonday(boundary.Add(-time.Nanosecond)).Format(time.DateOnly); got != "2026-12-28" {
		t.Fatal(got)
	}
	if got := hallMonday(boundary); !got.Equal(boundary) || got.Location() != shanghai {
		t.Fatal(got)
	}
}

func TestHallChampions(t *testing.T) {
	players := []rankCandidate{{AccountID: 1, Name: "Z", Level: 390, Power: 800, Best: 89}, {AccountID: 2, Name: "B", Level: 10, Rebirth: 1, Power: 700}, {AccountID: 3, Name: "A", Power: 800, Best: 41}}
	arena := store.ArenaRow{ID: 4, Points: 2345, Defense: store.PlayerData{Name: "D"}}
	g := store.Guild{Name: "Guild", LeaderAccountID: 5, Exp: 900}
	rec, mails := pickHall(hallMonday(time.Now()), false, 200, players, arena, g)
	if len(rec.Champions) != 5 || len(mails) != 5 {
		t.Fatal(rec, mails)
	}
	for i, id := range []int64{2, 3, 4, 1, 5} {
		if mails[i].AccountID != id || mails[i].Attachments[0].Gold != 200 || rec.Titles[id] != rec.Champions[i].Title {
			t.Fatal(i, mails[i], rec)
		}
	}
	if rec.Champions[4].Name != "Guild" {
		t.Fatal(rec)
	}
}

func TestHallRollExpiryAndNoDoubleSettlement(t *testing.T) {
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, filepath.Join(t.TempDir(), "hall.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	p, err := db.Create(ctx, "winner", "hash", 1)
	if err != nil {
		t.Fatal(err)
	}
	r := &Realm{content: loadTestContent(t), players: db, ranks: newRankBoard()}
	start := hallMonday(time.Now())
	next := start.AddDate(0, 0, 7)
	players := []rankCandidate{{AccountID: p.ID, Name: "winner", Level: 10, Power: 100}}
	refresh := func(at time.Time) {
		t.Helper()
		if err := r.refreshHall(at, players); err != nil {
			t.Fatal(err)
		}
	}
	count := func(n int) {
		t.Helper()
		mails, err := db.ListMails(ctx, p.ID, 10)
		if err != nil || len(mails) != n {
			t.Fatal(err, mails)
		}
	}
	refresh(start)
	count(0)
	if len(r.ranks.hall) != 1 || !r.ranks.hall[0].Baseline || r.ranks.hallTitle(p.ID, start) != "" {
		t.Fatal(r.ranks.hall)
	}
	refresh(next)
	count(2)
	if len(r.ranks.hall) != 2 || r.ranks.hall[0].Baseline {
		t.Fatal(r.ranks.hall)
	}
	end := next.AddDate(0, 0, 7)
	if got := r.ranks.hallTitle(p.ID, end.Add(-time.Second)); got != "巅峰王者 · 无双战神" || r.ranks.hallTitle(p.ID, end) != "" {
		t.Fatal(got)
	}
	refresh(next)
	r.ranks = newRankBoard()
	refresh(next)
	count(2)
	if r.ranks.hallTitle(p.ID, next) == "" {
		t.Fatal("lost title after restart")
	}
	wire, err := json.Marshal(r.rankResult())
	if err != nil || strings.Contains(string(wire), "Titles") {
		t.Fatal(string(wire), err)
	}
	rec, mails := pickHall(next, false, 123, players, store.ArenaRow{}, store.Guild{})
	if ok, err := db.SettleHall(rec.Week, []byte("{}"), mails); err != nil || ok {
		t.Fatal(ok, err)
	}
	count(2)
	refresh(end.AddDate(0, 0, 7))
	count(2)
	if !r.ranks.hall[0].Baseline {
		t.Fatal("gap must not mint retroactive prizes")
	}
}
