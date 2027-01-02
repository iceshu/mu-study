package game

import (
	"context"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestTowerSeason(t *testing.T) {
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
		w.recordTowerSeason(p.ID, []int{101, 10002, 101, 42}[i], now)
	}
	w.recordTowerSeason(ids[2], 2, now)
	w.recordTowerSeason(ids[3], 100, now)
	board := w.towerSeasonBoard(ids[3], now)
	top := board["top"].([]towerPlace)
	if board["month"] != "2027-01" || len(top) != 3 || top[0].Name != "Bravo" || top[1].Name != "Alpha" || top[0].Floor != 10002 || top[2].Floor != 101 || board["me"].(towerPlace).Rank != 4 {
		t.Fatal(board)
	}
	w.recordTowerSeason(ids[3], 1, next)
	r.settleTowerSeason(next)
	w.recordTowerSeason(ids[3], 100, now)
	r.settleTowerSeason(next.AddDate(0, 0, 4))
	if len(w.towerSeasonBoard(ids[3], now)["top"].([]towerPlace)) != 0 || w.towerSeasonBoard(ids[3], next)["me"].(towerPlace).Floor != 1 {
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

func TestTowerSeasonClearOnly(t *testing.T) {
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, t.TempDir()+"/tower.db")
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	a, err := db.Create(ctx, "tower", "hash", 1)
	if err != nil {
		t.Fatal(err)
	}
	w := &World{content: loadTestContent(t), players: db, log: discardLog()}
	e := &Entity{Kind: "player", Name: "tower", AccountID: a.ID, Level: 30}
	e.towerPrice(w.content.Tower, time.Now())
	e.tower.Best = 80
	w.sweepTower(e, w.content.Tower)
	w.tower = &towerRun{cfg: w.content.Tower, floor: 2, remaining: 2}
	towerKill(w, nil, e)
	if !e.tower.Swept || w.towerSeasonBoard(a.ID, time.Now())["me"].(towerPlace).Rank != 0 {
		t.Fatal("sweep or incomplete floor ranked")
	}
	towerKill(w, nil, e)
	if w.towerSeasonBoard(a.ID, time.Now())["me"].(towerPlace).Floor != 2 || e.tower.Best != 80 {
		t.Fatal("season uses lifetime best")
	}
}
