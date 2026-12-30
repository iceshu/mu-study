package game

import (
	"context"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestFishSeason(t *testing.T) {
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, filepath.Join(t.TempDir(), "season.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	c := loadTestContent(t)
	c.Weekly = WeeklyConfig{}
	c.FishContest = FishContestConfig{}
	w := &World{players: db, content: c}
	r := &Realm{players: db, content: c, log: discardLog()}
	next := time.Date(2027, 1, 1, 0, 0, 0, 0, shanghai).UTC()
	now := next.Add(-1)
	catch := func(e *Entity, at time.Time, g int) {
		t.Helper()
		if err := w.persistWeekly(e, at, store.WeeklyScore{Fish: g}); err != nil {
			t.Fatal(err)
		}
	}
	var last *Entity
	var ids []int64
	for i, name := range []string{"Alpha", "Bravo", "Charlie", "Delta"} {
		p, err := db.Create(ctx, name, "hash", 1)
		if err != nil {
			t.Fatal(err)
		}
		last = &Entity{AccountID: p.ID, Name: p.Username, Class: 1, Level: 1}
		ids = append(ids, p.ID)
		catch(last, now, []int{500, 700, 500, 450}[i])
		catch(last, now, 400)
	}
	b := w.fishSeasonBoard(last.AccountID, now)
	top := b["top"].([]store.FishPlace)
	if b["month"] != "2026-12" || len(top) != 3 || top[0].Grams != 700 || top[1].ID != ids[0] || b["me"].(store.FishPlace).Rank != 4 {
		t.Fatal(b)
	}
	catch(last, next, 100)
	r.settleFishSeason(next)
	catch(last, now, 9999)
	r.settleFishSeason(next.Add(time.Hour))
	for i, g := range []int{60000, 100000, 30000, 0} {
		mails, err := db.ListMails(ctx, ids[i], 10)
		if err != nil {
			t.Fatal(err)
		}
		if g == 0 && len(mails) == 0 {
			continue
		}
		if len(mails) != 1 || len(mails[0].Attachments) != 1 || mails[0].Attachments[0].Gold != g {
			t.Fatal(i, mails)
		}
	}
	if w.fishSeasonBoard(ids[3], next)["me"].(store.FishPlace).Grams != 100 || len(w.fishSeasonBoard(ids[3], now)["top"].([]store.FishPlace)) != 0 {
		t.Fatal("month isolation")
	}
}
