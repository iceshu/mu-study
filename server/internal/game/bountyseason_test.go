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

func TestBountySeason(t *testing.T) {
	b, reopen := friendFixture(t, 4)
	c := loadTestContent(t)
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.players, w.content = b.db, c
	next := time.Date(2027, 1, 1, 0, 0, 0, 0, shanghai).UTC()
	now := next.Add(-time.Nanosecond)
	var players [4]*Entity
	act := func(e *Entity, at time.Time) {
		t.Helper()
		c.Bounty.rotate(&e.bounty, at)
		o := c.Bounty.byID[e.bounty.Slots[0].ID]
		request := bountyRequest{"accept", e.bounty.Date, 0, o.ID}
		w.bountyAction(e, request, at)
		request.Action = "claim"
		before := e.Gold
		w.bountyAction(e, request, at) // incomplete
		w.bountyEvent(e, o.Kind, o.Target, o.Goal, at)
		w.bountyAction(e, request, at)
		w.bountyAction(e, request, at) // replay
		if e.Gold != before+o.Gold || !e.bounty.Slots[0].Claimed {
			t.Fatal(e.bounty)
		}
	}
	for i, n := range []int{2, 3, 2, 1} {
		e := &Entity{AccountID: int64(i + 1), Name: fmt.Sprintf("user%d", i+1), Class: 1, Level: 1}
		players[i] = e
		for j := 0; j < n; j++ {
			act(e, now.AddDate(0, 0, -j))
		}
	}
	b = reopen()
	w.players = b.db
	board := w.bountySeasonBoard(4, now)
	top := board["top"].([]craftPlace)
	if board["month"] != "2026-12" || len(top) != 3 || top[0].Name != "user2" || top[0].Count != 3 || top[1].Name != "user1" || top[1].Count != 2 || board["me"].(craftPlace).Rank != 4 {
		t.Fatal(board)
	}
	act(players[3], next)
	r := &Realm{players: b.db, content: c, log: discardLog()}
	r.settleBountySeason(next)
	act(players[3], now)
	r.settleBountySeason(next.Add(time.Hour))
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
	if w.bountySeasonBoard(4, next)["me"].(craftPlace).Count != 1 || len(w.bountySeasonBoard(4, now)["top"].([]craftPlace)) != 0 {
		t.Fatal("month isolation")
	}
}

func TestBountySeasonConfig(t *testing.T) {
	c := loadTestContent(t)
	path := filepath.Join(t.TempDir(), "bountyseason.yaml")
	for _, bad := range []string{"[1,1]", "[1,2,1]", "[5,4,0]", "[1000001,2,1]"} {
		if err := os.WriteFile(path, []byte("gold: "+bad), 0600); err != nil {
			t.Fatal(err)
		}
		if c.loadBountySeason(path) == nil {
			t.Fatal(bad)
		}
	}
}
