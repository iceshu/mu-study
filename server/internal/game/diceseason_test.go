package game

import (
	"context"
	"fmt"
	"math/rand/v2"
	"os"
	"path/filepath"
	"sync/atomic"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestDiceSeason(t *testing.T) {
	b, reopen := friendFixture(t, 4)
	c := loadTestContent(t)
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.players, w.content = b.db, c

	next := time.Date(2027, 1, 1, 0, 0, 0, 0, shanghai).UTC()
	now := next.Add(-time.Nanosecond)
	var players [4]*Entity
	boardAt := func(at time.Time) map[string]any {
		return w.countSeasonBoard(store.DiceSeason, c.DiceSeason, players[3].AccountID, at)
	}
	// Use the real roll path; stop at the requested number of wins.
	w.rnd = rand.New(rand.NewPCG(7, 21))
	var loss, tie bool
	act := func(e *Entity, at time.Time) {
		t.Helper()
		day := dailyDate(at)
		for {
			round := diceProgress(e.ach.Dice, day).Played + 1
			q := diceRequest{"roll", day, round, c.Dice.Wagers[round%3]}
			out := w.playDice(e, q, day)
			if out["msg"] != "" {
				t.Fatal(out)
			}
			if w.playDice(e, q, day)["delta"] != nil {
				t.Fatal("accepted replay")
			}
			switch d := out["delta"].(int); {
			case d > 0:
				return
			case d < 0:
				loss = true
			default:
				tie = true
			}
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
	if !loss || !tie {
		t.Fatal("expected losses and draws in fixture")
	}
	r := &Realm{players: b.db, content: c, log: discardLog()}
	r.settleDiceSeason(next)
	act(players[3], now)
	r.settleDiceSeason(next.Add(time.Hour))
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

func TestDiceSeasonConfig(t *testing.T) {
	c := loadTestContent(t)
	path := filepath.Join(t.TempDir(), "diceseason.yaml")
	optional := Content{Dice: c.Dice}
	if err := optional.loadDiceSeason(path); err != nil || len(optional.DiceSeason) != 0 {
		t.Fatal("missing config should disable season", err)
	}
	for _, bad := range []string{"[1,1]", "[1,2,1]", "[5,4,0]", "[1000001,2,1]"} {
		if err := os.WriteFile(path, []byte("gold: "+bad), 0600); err != nil {
			t.Fatal(err)
		}
		if c.loadDiceSeason(path) == nil {
			t.Fatal(bad)
		}
	}
}
