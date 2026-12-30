package game

import (
	"context"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestFashionEnterVoteSettle(t *testing.T) {
	ctx := context.Background()
	path := filepath.Join(t.TempDir(), "show.db")
	db, err := store.OpenSQLite(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { db.Close() }()
	c := loadTestContent(t)
	w := &World{players: db, content: c}
	var players []*Entity
	for _, name := range []string{"alice", "boris", "carol", "daniel", "eliza"} {
		p, err := db.Create(ctx, name, "hash", 1)
		if err != nil {
			t.Fatal(err)
		}
		e := &Entity{AccountID: p.ID}
		e.ach.Costumes = 3
		players = append(players, e)
	}
	monday := time.Date(2027, 1, 3, 16, 0, 0, 0, time.UTC)
	now := monday.Add(-time.Second)
	run := func(i int, action string, id int, entry int64) fashionResult {
		t.Helper()
		b := w.fashion(players[i], proto.FashionRequest{Action: action, Week: "2026-12-28", Costume: id, Entry: entry}, now)
		if b.Week == "" {
			t.Fatal(b.Msg)
		}
		return b
	}
	if b := run(0, "enter", 3, 0); b.Entered != 0 || len(b.Rows) != 0 {
		t.Fatal(b)
	}
	a := run(0, "enter", 1, 0)
	if len(a.Rows) != 1 || !a.Rows[0].Mine {
		t.Fatal(a)
	}
	first := a.Rows[0].Serial
	if b := run(0, "enter", 2, 0); b.Entered != 1 || len(b.Rows) != 1 {
		t.Fatal(b)
	}
	run(1, "enter", 2, 0)
	b := run(2, "enter", 1, 0)
	second := b.Rows[1].Serial
	if run(0, "vote", 0, first).Voted != 0 || run(0, "vote", 0, 999).Voted != 0 {
		t.Fatal("self or unknown vote")
	}
	run(0, "vote", 0, second)
	run(1, "vote", 0, first)
	run(3, "vote", 0, second)
	b = run(3, "vote", 0, first)
	if b.Voted != second || b.Rows[0].Serial != second || b.Rows[0].Votes != 2 || b.Rows[1].Votes != 1 {
		t.Fatal(b)
	}
	r := &Realm{players: db, content: c, log: discardLog()}
	r.settleFashion(now)
	db.Close()
	db, err = store.OpenSQLite(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	r.players = db
	w.players = db
	if b = run(1, "info", 0, 0); len(b.Rows) != 3 || b.Voted != first {
		t.Fatal(b)
	}
	r.settleFashion(monday)
	r.settleFashion(monday)
	for i, want := range []int{18000, 30000, 0} {
		m, err := db.ListMails(ctx, players[i].AccountID, 10)
		if err != nil || want == 0 && len(m) != 0 || want > 0 && (len(m) != 1 || m[0].Attachments[0].Gold != want) {
			t.Fatal(i, m, err)
		}
	}
	if b = run(4, "enter", 1, 0); len(b.Rows) != 0 {
		t.Fatal("reopened settled week")
	}
	now = monday
	if b = run(0, "enter", 1, 0); b.Entered != 0 || b.Voted != 0 || len(b.Rows) != 0 {
		t.Fatal("stale request", b)
	}
}
