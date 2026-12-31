package game

import (
	"context"
	"os"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestTrialSeasonConfig(t *testing.T) {
	path := t.TempDir() + "/trialseason.yaml"
	var c Content
	if err := c.loadTrialSeason(path); err != nil || len(c.TrialSeason) != 0 {
		t.Fatal("missing config should disable the board", err)
	}
	for _, tc := range []struct {
		count int
		gold  string
	}{
		{0, "[10, 9, 8]"}, {4, "[10, 9]"}, {4, "[10, 0, 8]"},
		{4, "[10, 11, 8]"}, {4, "[1000001, 9, 8]"},
	} {
		c.Trial.Count = tc.count
		if err := os.WriteFile(path, []byte("gold: "+tc.gold), 0600); err != nil {
			t.Fatal(err)
		}
		if c.loadTrialSeason(path) == nil {
			t.Fatal("accepted missing trial or invalid gold", tc)
		}
	}
}

func TestTrialSeason(t *testing.T) {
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
		w.recordTrialSeason(p.ID, []int{99, 100, 99, 42}[i], now)
	}
	w.recordTrialSeason(ids[2], 2, now)
	w.recordTrialSeason(ids[3], 41, now)
	board := w.trialSeasonBoard(ids[3], now)
	top := board["top"].([]trialPlace)
	if board["month"] != "2027-01" || len(top) != 3 || top[0].Name != "Bravo" || top[1].Name != "Alpha" || top[2].Wave != 99 || board["me"].(trialPlace).Rank != 4 {
		t.Fatal(board)
	}
	w.recordTrialSeason(ids[3], 1, next)
	r.settleTrialSeason(next)
	w.recordTrialSeason(ids[3], 100, now)
	r.settleTrialSeason(next.AddDate(0, 0, 4))
	if len(w.trialSeasonBoard(ids[3], now)["top"].([]trialPlace)) != 0 || w.trialSeasonBoard(ids[3], next)["me"].(trialPlace).Wave != 1 {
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
