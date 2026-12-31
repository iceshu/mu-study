package game

import (
	"context"
	"os"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestCraftSeason(t *testing.T) {
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, filepath.Join(t.TempDir(), "season.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	c := loadTestContent(t)
	w := &World{players: db, content: c}
	r := &Realm{players: db, content: c, log: discardLog()}
	next := time.Date(2027, 1, 1, 0, 0, 0, 0, shanghai).UTC()
	now := next.Add(-1)
	var ids []int64
	var e *Entity
	v := &c.Craft.Recipes[1]
	makeOne := func(at time.Time, quality string) {
		t.Helper()
		e.ach.Garden.Herbs = v.Herbs
		e.ach.Fishing.Stock[v.Fish-1] = v.FishQty
		v.Success, v.Crit = 100, 100
		if quality == "fail" {
			v.Success = 0
		}
		if got, msg := w.craft(e, v.ID, at); got != quality {
			t.Fatal(got, msg)
		}
	}
	for i, name := range []string{"Alpha", "Bravo", "Charlie", "Delta"} {
		p, err := db.Create(ctx, name, "hash", 1)
		if err != nil {
			t.Fatal(err)
		}
		ids = append(ids, p.ID)
		e = &Entity{AccountID: p.ID, Name: p.Username, Class: 1, Level: 1}
		if q, _ := w.craft(e, v.ID, now); q != "" {
			t.Fatal("missing ingredients")
		}
		makeOne(now, "fail")
		for j := 0; j < []int{1, 2, 1, 0}[i]; j++ {
			makeOne(now, "critical")
		}
	}
	b := w.craftSeasonBoard(e.AccountID, now)
	top := b["top"].([]craftPlace)
	if b["month"] != "2026-12" || len(top) != 3 || top[0].Count != 3 || top[1].Name != "Alpha" || b["me"].(craftPlace).Rank != 4 {
		t.Fatal(b)
	}
	makeOne(next, "critical")
	r.settleCraftSeason(next)
	makeOne(now, "critical")
	r.settleCraftSeason(next.Add(time.Hour))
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
	if w.craftSeasonBoard(e.AccountID, next)["me"].(craftPlace).Count != 1 || len(w.craftSeasonBoard(e.AccountID, now)["top"].([]craftPlace)) != 0 {
		t.Fatal("month isolation")
	}
}

func TestCraftSeasonConfig(t *testing.T) {
	c := loadTestContent(t)
	path := filepath.Join(t.TempDir(), "craftseason.yaml")
	for _, bad := range []string{"[1,1]", "[1,2,1]", "[5,4,0]", "[1000001,2,1]"} {
		if err := os.WriteFile(path, []byte("gold: "+bad), 0600); err != nil {
			t.Fatal(err)
		}
		if c.loadCraftSeason(path) == nil {
			t.Fatal(bad)
		}
	}
}
