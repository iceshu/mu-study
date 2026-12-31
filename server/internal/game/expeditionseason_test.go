package game

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"sync/atomic"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestExpeditionSeason(t *testing.T) {
	b, reopen := friendFixture(t, 4)
	c := loadTestContent(t)
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.players, w.content = b.db, c

	next := time.Date(2027, 1, 1, 0, 0, 0, 0, shanghai).UTC()
	now := next.Add(-time.Nanosecond)
	var players [4]*Entity
	boardAt := func(at time.Time) map[string]any {
		return w.countSeasonBoard(store.ExpeditionSeason, c.ExpeditionSeason, players[3].AccountID, at)
	}
	act := func(e *Entity, at time.Time) {
		t.Helper()
		e.sprites.Pets.Levels[0] = 1
		start := at.Add(-time.Duration(c.Expedition[0].Seconds) * time.Second)
		dispatch := spriteRequest{Action: "dispatch", ID: 1, Fee: 1, Level: e.sprites.Expeditions[0].Serial}
		if msg := w.spriteActionAt(e, dispatch, start); msg != "" {
			t.Fatal(msg)
		}
		claim := spriteRequest{Action: "claim_trip", ID: 1, Level: dispatch.Level + 1}
		if w.spriteActionAt(e, claim, at.Add(-time.Second)) == "" {
			t.Fatal("early claim")
		}
		if msg := w.spriteActionAt(e, claim, at); msg != "" {
			t.Fatal(msg)
		}
		if w.spriteActionAt(e, claim, at) == "" {
			t.Fatal("accepted replay")
		}
	}
	for i, n := range []int{2, 3, 2, 1} {
		e := &Entity{AccountID: int64(i + 1), Name: fmt.Sprintf("user%d", i+1), Class: 1, Level: 80, Gold: 50000}
		players[i] = e
		w.recompute(e, true)
		for j := 0; j < n; j++ {
			act(e, now.Add(time.Duration(j-n+1)*time.Hour))

		}
	}
	b = reopen()
	w.players = b.db
	board := boardAt(now)
	top := board["top"].([]craftPlace)
	if board["month"] != "2026-12" || len(top) != 3 || top[0].Name != "user2" || top[0].Count != 3 || top[1].Name != "user1" || top[1].Count != 2 || board["me"].(craftPlace).Rank != 4 {
		t.Fatal(board)
	}
	c.Weekly.Gold = nil
	act(players[3], next)
	r := &Realm{players: b.db, content: c, log: discardLog()}
	r.settleExpeditionSeason(next)
	act(players[3], now)
	r.settleExpeditionSeason(next.Add(time.Hour))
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

func TestExpeditionSeasonConfig(t *testing.T) {
	c := loadTestContent(t)
	path := filepath.Join(t.TempDir(), "expeditionseason.yaml")
	optional := Content{Expedition: c.Expedition}
	if err := optional.loadExpeditionSeason(path); err != nil || len(optional.ExpeditionSeason) != 0 {
		t.Fatal("missing config should disable season", err)
	}
	for _, bad := range []string{"[1,1]", "[1,2,1]", "[5,4,0]", "[1000001,2,1]"} {
		if err := os.WriteFile(path, []byte("gold: "+bad), 0600); err != nil {
			t.Fatal(err)
		}
		if c.loadExpeditionSeason(path) == nil {
			t.Fatal(bad)
		}
	}
}
