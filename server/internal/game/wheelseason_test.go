package game

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"sync/atomic"
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestWheelSeason(t *testing.T) {
	b, reopen := friendFixture(t, 4)
	c := loadTestContent(t)
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.players, w.content = b.db, c

	next := time.Date(2027, 1, 1, 0, 0, 0, 0, shanghai).UTC()
	now := next.Add(-time.Nanosecond)
	var players [4]*Entity
	boardAt := func(at time.Time) map[string]any {
		return w.countSeasonBoard(store.WheelSeason, c.WheelSeason, players[3].AccountID, at)
	}
	act := func(e *Entity, at time.Time) {
		t.Helper()
		q := proto.WheelRequest{Action: "spin", Used: wheelUsed(e, dailyDate(at))}
		if q.Used > 0 {
			q.Fee = c.Wheel.Fee
		}
		if i, msg := w.spinWheel(e, at, q); i < 0 {
			t.Fatal(msg)
		}
		if i, _ := w.spinWheel(e, at, q); i >= 0 {
			t.Fatal("replay accepted")
		}
	}
	for i, n := range []int{2, 3, 2, 1} {
		e := &Entity{AccountID: int64(i + 1), Name: fmt.Sprintf("user%d", i+1), Class: 1, Level: 80, Gold: 50000}
		players[i] = e
		for j := 0; j < n; j++ {
			if j == 0 {
				act(e, now.Add(-24*time.Hour))
			} else {
				act(e, now)
			}
		}
	}
	b = reopen()
	w.players = b.db
	board := boardAt(now)
	top := board["top"].([]craftPlace)
	if board["month"] != "2026-12" || len(top) != 3 || top[0].Name != "user2" || top[0].Count != 3 || top[1].Name != "user1" || top[1].Count != 2 || board["me"].(craftPlace).Rank != 4 {
		t.Fatal(board)
	}
	act(players[3], next)
	r := &Realm{players: b.db, content: c, log: discardLog()}
	r.settleWheelSeason(next)
	act(players[3], now)
	r.settleWheelSeason(next.Add(time.Hour))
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
	if boardAt(next)["me"].(craftPlace).Count != 1 || len(boardAt(now)["top"].([]craftPlace)) != 0 {
		t.Fatal("month isolation")
	}
}

func TestWheelSeasonConfig(t *testing.T) {
	c := loadTestContent(t)
	path := filepath.Join(t.TempDir(), "wheelseason.yaml")
	optional := Content{Wheel: c.Wheel}
	if err := optional.loadWheelSeason(path); err != nil || len(optional.WheelSeason) != 0 {
		t.Fatal("missing config should disable season", err)
	}
	for _, bad := range []string{"[1,1]", "[1,2,1]", "[5,4,0]", "[1000001,2,1]"} {
		if err := os.WriteFile(path, []byte("gold: "+bad), 0600); err != nil {
			t.Fatal(err)
		}
		if c.loadWheelSeason(path) == nil {
			t.Fatal(bad)
		}
	}
}
