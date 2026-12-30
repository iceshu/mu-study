package game

import (
	"context"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/store"
)

func ladderRules(t *testing.T) LadderConfig {
	t.Helper()
	var c Content
	if err := c.loadLadder("../../configs/ladder.yaml"); err != nil {
		t.Fatal(err)
	}
	return c.Ladder
}
func TestLadderThresholds(t *testing.T) {
	l := ladderRules(t)
	for i, d := range l.Divisions {
		if l.division(d.Min) != i || i > 0 && l.division(d.Min-1) != i-1 {
			t.Fatal(d)
		}
	}
	p := store.LadderProgress{Score: 499, Promoting: true, Wins: 1}
	l.play(&p, 1, true)
	l.play(&p, 1, true)
	if p.Score != 525 || p.Promoting || p.Peak != 525 {
		t.Fatal(p)
	}
}
func TestLadderPromotion(t *testing.T) {
	l := ladderRules(t)
	var p store.LadderProgress
	for i := 0; i < 4; i++ {
		l.play(&p, 1, true)
	}
	if !p.Promoting || p.Score != 99 || p.Wins != 0 {
		t.Fatal(p)
	}
	l.play(&p, 1, false)
	l.play(&p, 2, true)
	if !p.Promoting || p.Wins != 1 || p.Losses != 1 {
		t.Fatal(p)
	}
	failed := p
	l.play(&failed, 2, false)
	if failed.Promoting || failed.Score != 89 || failed.Wins+failed.Losses != 0 {
		t.Fatal(failed)
	}
	l.play(&p, 2, true)
	if p.Promoting || p.Score != 100 || p.Peak != 100 || p.Wins+p.Losses != 0 {
		t.Fatal(p)
	}
}
func TestLadderDecay(t *testing.T) {
	l := ladderRules(t)
	p := store.LadderProgress{Score: 199, Peak: 199, LastDay: 2, Promoting: true, Wins: 1}
	if l.project(p, 5) != p {
		t.Fatal("early decay")
	}
	for i := 0; i < 2; i++ {
		q := l.project(p, 7)
		if q.Score != 183 || q.Peak != 199 || q.Promoting || q.Wins != 0 {
			t.Fatal(q)
		}
	}
	l.play(&p, 7, false)
	if l.project(p, 7).Score != 173 || l.project(p, 31).Score != 5 {
		t.Fatal(p)
	}
}
func TestLadderSeasonSettle(t *testing.T) {
	l := ladderRules(t)
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, filepath.Join(t.TempDir(), "season.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	for _, name := range []string{"first", "second"} {
		a, err := db.Create(ctx, name, "hash", 1)
		if err != nil {
			t.Fatal(err)
		}
		if err = db.ArenaSnapshot(store.PlayerData{AccountID: a.ID}, "2026-12-01"); err != nil {
			t.Fatal(err)
		}
	}
	boundary := time.Date(2026, 12, 31, 16, 0, 0, 0, time.UTC)
	prev, current := ladderSeason(boundary.Add(-time.Second)), ladderSeason(boundary)
	if prev != "2026-12" || current != "2027-01" {
		t.Fatal(prev, current)
	}
	for _, s := range []string{prev, current} {
		_, err = db.ArenaScore(1, 2, func(int, int) int { return 16 }, s, func(p *store.LadderProgress) { p.Score = 90; p.Peak = 100 }, false)
		if err != nil {
			t.Fatal(err)
		}
	}
	for i := 0; i < 2; i++ {
		if err = db.SettleLadder(current, l.reward); err != nil {
			t.Fatal(err)
		}
	}
	mails, err := db.ListMails(ctx, 1, 10)
	if err != nil || len(mails) != 1 || mails[0].Attachments[0].Gold != 25000 {
		t.Fatal(mails, err)
	}
	if p, err := db.Ladder(prev, 1); err != nil || p.Peak != 0 {
		t.Fatal(p, err)
	}
	if p, err := db.Ladder(current, 1); err != nil || p.Peak != 100 {
		t.Fatal(p, err)
	}
}
