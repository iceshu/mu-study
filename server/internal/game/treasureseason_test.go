package game

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"sync/atomic"
	"testing"
	"time"
)

func TestTreasureSeason(t *testing.T) {
	b, reopen := friendFixture(t, 4)
	c := loadTestContent(t)
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.players, w.content = b.db, c
	c.Treasure.Ambush, c.Treasure.Cap = 0, 3
	next := time.Date(2027, 1, 1, 0, 0, 0, 0, shanghai).UTC()
	now := next.Add(-time.Nanosecond)
	var players [4]*Entity
	act := func(e *Entity, at time.Time) {
		t.Helper()
		spot := e.ach.Treasure
		e.X, e.Y = spot.X, spot.Y
		before := e.Gold
		if msg, _ := w.digTreasure(e, at); e.Gold <= before {
			t.Fatal(msg)
		}
	}
	for i, n := range []int{2, 3, 2, 1} {
		e := &Entity{AccountID: int64(i + 1), Name: fmt.Sprintf("user%d", i+1), Class: 1, Level: 1}
		players[i] = e
		e.X, e.Y = w.terrain.Spawn()
		w.addItem(e, Item{TplID: tplAdvanced, Count: 1})
		if msg := w.openTreasure(e, tplAdvanced, now); msg != "" {
			t.Fatal(msg)
		}
		if msg, _ := w.digTreasure(e, now); msg != "请到藏宝点挖掘" {
			t.Fatal(msg)
		}
		for j := 0; j < n; j++ {
			act(e, now)
		}
	}
	b = reopen()
	w.players = b.db
	board := w.treasureSeasonBoard(4, now)
	top := board["top"].([]craftPlace)
	if board["month"] != "2026-12" || len(top) != 3 || top[0].Name != "user2" || top[0].Count != 3 || top[1].Name != "user1" || top[1].Count != 2 || board["me"].(craftPlace).Rank != 4 {
		t.Fatal(board)
	}
	act(players[3], next)
	r := &Realm{players: b.db, content: c, log: discardLog()}
	r.settleTreasureSeason(next)
	act(players[3], now)
	r.settleTreasureSeason(next.Add(time.Hour))
	for i, gold := range []int{60000, 100000, 30000, 0} {
		mails, err := b.db.ListMails(context.Background(), int64(i+1), 10)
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
	if w.treasureSeasonBoard(4, next)["me"].(craftPlace).Count != 1 || len(w.treasureSeasonBoard(4, now)["top"].([]craftPlace)) != 0 {
		t.Fatal("month isolation")
	}
}

func TestTreasureSeasonConfig(t *testing.T) {
	c := loadTestContent(t)
	path := filepath.Join(t.TempDir(), "treasureseason.yaml")
	for _, bad := range []string{"[1,1]", "[1,2,1]", "[5,4,0]", "[1000001,2,1]"} {
		if err := os.WriteFile(path, []byte("gold: "+bad), 0600); err != nil {
			t.Fatal(err)
		}
		if c.loadTreasureSeason(path) == nil {
			t.Fatal(bad)
		}
	}
}
