package game

import (
	"context"
	"fmt"
	"math"
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestEscortSeason(t *testing.T) {
	b, reopen := friendFixture(t, 4)
	c := loadTestContent(t)
	w := &World{players: b.db, content: c}
	next := time.Date(2027, 1, 1, 0, 0, 0, 0, shanghai).UTC()
	now := next.Add(-time.Nanosecond)
	var players [4]*Entity
	run := &escortRun{tier: 3, cart: &Entity{HP: 10, MaxHP: 100}}
	act := func(e *Entity, at time.Time, share bool) {
		t.Helper()
		if msg, ok := w.escortReward(e, run, at, share); !ok {
			t.Fatal(msg)
		}
	}
	for i, n := range []int{2, 3, 2, 1} {
		e := &Entity{AccountID: int64(i + 1), Name: fmt.Sprintf("user%d", i+1), Class: 1, Level: 1}
		players[i] = e
		act(e, now, true)
		for j := 0; j < n; j++ {
			act(e, now, false)
		}
	}
	failed := *players[3]
	failed.Gold = math.MaxInt
	if _, ok := w.escortReward(&failed, run, now, false); ok {
		t.Fatal("gold cap")
	}
	b = reopen()
	w.players = b.db
	board := w.escortSeasonBoard(4, now)
	top := board["top"].([]craftPlace)
	if board["month"] != "2026-12" || len(top) != 3 || top[0].Name != "user2" || top[0].Count != 3 || top[1].Name != "user1" || top[1].Count != 2 || board["me"].(craftPlace).Rank != 4 {
		t.Fatal(board)
	}
	act(players[3], next, false)
	r := &Realm{players: b.db, content: c, log: discardLog()}
	r.settleEscortSeason(next)
	act(players[3], now, false)
	r.settleEscortSeason(next.Add(time.Hour))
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
	if w.escortSeasonBoard(4, next)["me"].(craftPlace).Count != 1 || len(w.escortSeasonBoard(4, now)["top"].([]craftPlace)) != 0 {
		t.Fatal("month isolation")
	}
}

func TestEscortSeasonConfig(t *testing.T) {
	c := loadTestContent(t)
	path := filepath.Join(t.TempDir(), "escortseason.yaml")
	for _, bad := range []string{"[1,1]", "[1,2,1]", "[5,4,0]", "[1000001,2,1]"} {
		if err := os.WriteFile(path, []byte("gold: "+bad), 0600); err != nil {
			t.Fatal(err)
		}
		if c.loadEscortSeason(path) == nil {
			t.Fatal(bad)
		}
	}
}
