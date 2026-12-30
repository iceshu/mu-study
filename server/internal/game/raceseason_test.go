package game

import (
	"context"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestRaceSeasonPointsAndTiers(t *testing.T) {
	c := loadTestContent(t)
	for ms, want := range map[int]int{0: 0, 9500: 10, 9501: 6, 15000: 6, 15001: 3, 60000: 3, 60001: 0} {
		if got := c.seasonPoints(ms); got != want {
			t.Errorf("%d ms: got %d want %d", ms, got, want)
		}
	}
	for score, want := range map[int]int{59: 0, 60: 30000, 179: 30000, 180: 80000, 359: 80000, 360: 160000, 930: 160000} {
		mail := c.RaceSeason.award("2026-12", 1, score)
		if want == 0 {
			if mail != nil {
				t.Fatal(mail)
			}
			continue
		}
		if mail == nil || len(mail.Attachments) != 1 || mail.Attachments[0].Gold != want {
			t.Fatal(score, mail)
		}
	}
}
func TestRaceSeasonMonthlySettlement(t *testing.T) {
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, filepath.Join(t.TempDir(), "season.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	p, err := db.Create(ctx, "rider", "hash", 1)
	if err != nil {
		t.Fatal(err)
	}
	c := loadTestContent(t)
	w := &World{players: db, content: c}
	r := &Realm{players: db, content: c, log: discardLog()}
	e := &Entity{AccountID: p.ID, Name: p.Username, Class: 1, Level: 1}
	jan := time.Date(2026, 12, 31, 16, 0, 0, 0, time.UTC)
	dec := jan.Add(-time.Nanosecond)
	finish := func(now time.Time, ms int) {
		t.Helper()
		if err := w.persistWeekly(e, now, store.WeeklyScore{Race: ms}); err != nil {
			t.Fatal(err)
		}
	}
	for i := 0; i < 18; i++ {
		finish(dec, 9000)
	}
	finish(jan, 12000)
	if w.raceSeasonState(e, dec)["score"] != 180 || w.raceSeasonState(e, jan)["score"] != 6 {
		t.Fatal("incorrect month totals")
	}
	r.settleRaceSeason(dec)
	if m, err := db.ListMails(ctx, p.ID, 10); err != nil || len(m) != 0 {
		t.Fatal(m, err)
	}
	r.settleRaceSeason(jan)
	finish(dec, 16000) // late world tick must not reopen December
	r.settleRaceSeason(jan)
	if w.raceSeasonState(e, dec)["score"] != 0 || w.raceSeasonState(e, jan)["score"] != 9 {
		t.Fatal("settlement watermark")
	}
	r.settleRaceSeason(jan.AddDate(0, 2, 0))
	m, err := db.ListMails(ctx, p.ID, 10)
	if err != nil || len(m) != 1 || m[0].Attachments[0].Gold != 80000 {
		t.Fatal(m, err)
	}
}
