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
)

func TestDuelSeason(t *testing.T) {
	b, reopen := friendFixture(t, 4)
	c := loadTestContent(t)
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.players, w.content = b.db, c
	next := time.Date(2027, 1, 1, 0, 0, 0, 0, shanghai).UTC()
	now := next.Add(-time.Nanosecond)
	var players [4]*Entity
	for i := range players {
		id := int64(i + 1)
		e := &Entity{ID: id, Kind: "player", AccountID: id, Name: fmt.Sprintf("user%d", id), Class: 1, Level: 1, HP: 100, MaxHP: 100, Gold: 10000}
		players[i], w.entities[id] = e, e
	}
	act := func(e *Entity, at time.Time) {
		t.Helper()
		other := players[e.ID%4]
		e.Atk, e.DmgMin, other.Atk, other.DmgMin = 200, 200, 1, 1
		other.duelAfter = time.Time{}
		gold := (e.duelWins % 2) * c.Duel.Wager
		w.duelAction(other, proto.DuelRequest{Action: "invite", Target: e.ID, Gold: gold}, at.Add(-time.Second))
		if e.challenge == nil {
			t.Fatal("missing invite")
		}
		q := proto.DuelRequest{Action: "accept", Token: e.challenge.token, Gold: gold}
		w.duelAction(e, proto.DuelRequest{Action: "season"}, at)
		w.duelAction(e, q, at)
		w.duelAction(e, q, at)
	}
	for i, n := range []int{2, 3, 2, 1} {
		for j := 0; j < n; j++ {
			act(players[i], now.AddDate(0, 0, -j))
		}
	}
	b = reopen()
	w.players = b.db
	board := w.duelSeasonBoard(4, now)
	top := board["top"].([]craftPlace)
	if board["month"] != "2026-12" || len(top) != 3 || top[0].Name != "user2" || top[0].Count != 3 || top[1].Name != "user1" || top[1].Count != 2 || board["me"].(craftPlace).Rank != 4 {
		t.Fatal(board)
	}
	act(players[3], next)
	r := &Realm{players: b.db, content: c, log: discardLog()}
	r.settleDuelSeason(next)
	act(players[3], now)
	r.settleDuelSeason(next.Add(time.Hour))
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
	if w.duelSeasonBoard(4, next)["me"].(craftPlace).Count != 1 || len(w.duelSeasonBoard(4, now)["top"].([]craftPlace)) != 0 {
		t.Fatal("month isolation")
	}
}

func TestDuelSeasonConfig(t *testing.T) {
	c := loadTestContent(t)
	path := filepath.Join(t.TempDir(), "duelseason.yaml")
	for _, bad := range []string{"[1,1]", "[1,2,1]", "[5,4,0]", "[1000001,2,1]"} {
		if err := os.WriteFile(path, []byte("gold: "+bad), 0600); err != nil {
			t.Fatal(err)
		}
		if c.loadDuelSeason(path) == nil {
			t.Fatal(bad)
		}
	}
}
