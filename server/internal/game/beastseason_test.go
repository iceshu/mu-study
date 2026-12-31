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

func TestBeastSeason(t *testing.T) {
	b, reopen := friendFixture(t, 4)
	c := loadTestContent(t)
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.players, w.content = b.db, c

	next := time.Date(2027, 1, 1, 0, 0, 0, 0, shanghai).UTC()
	now := next.Add(-time.Nanosecond)
	var players [4]*Entity
	boardAt := func(at time.Time) map[string]any {
		return w.countSeasonBoard(store.BeastSeason, c.BeastSeason, players[3].AccountID, at)
	}
	w.realm = &Realm{ranks: newRankBoard()}
	act := func(e *Entity, at time.Time, win bool) {
		t.Helper()
		rival := beastTeam{account: 99, Name: "mirror", Mount: 1, Pet: 2, Charge: 26, Strike: 26}
		e.mounts = store.Mounts{Owned: 8, Equipped: 4, Stars: [4]int{0, 0, 0, 10}}
		e.sprites.Pets = store.Pets{Active: 1, Levels: [4]int{20}}
		if !win {
			e.mounts = store.Mounts{Owned: 1, Equipped: 1}
			e.sprites.Pets.Levels[0], rival.Strike = 1, 124
		}
		w.realm.ranks.beasts = []beastTeam{rival}
		me := makeBeast(e.AccountID, e.Name, e.mounts, e.sprites)
		q := spriteRequest{Action: "beast", ID: beastTicket(me, rival, dailyDate(at)), Level: e.sprites.Beast.Serial}
		if msg := w.spriteActionAt(e, q, at); msg != "" {
			t.Fatal(msg)
		}
		if w.spriteActionAt(e, q, at) == "" {
			t.Fatal("accepted replay")
		}
	}
	for i, n := range []int{2, 3, 2, 1} {
		e := &Entity{AccountID: int64(i + 1), Name: fmt.Sprintf("user%d", i+1), Class: 1, Level: 80, Gold: 50000}
		players[i] = e
		w.recompute(e, true)
		for j := 0; j < n; j++ {
			if j == 0 {
				act(e, now.Add(-24*time.Hour), true)
				act(e, now.Add(-24*time.Hour), false)
			} else {
				act(e, now, true)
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
	c.Weekly.Gold = nil
	act(players[3], next, true)
	r := &Realm{players: b.db, content: c, log: discardLog()}
	r.settleBeastSeason(next)
	act(players[3], now, true)
	r.settleBeastSeason(next.Add(time.Hour))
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

func TestBeastSeasonConfig(t *testing.T) {
	c := loadTestContent(t)
	path := filepath.Join(t.TempDir(), "beastseason.yaml")
	optional := Content{Beast: c.Beast}
	if err := optional.loadBeastSeason(path); err != nil || len(optional.BeastSeason) != 0 {
		t.Fatal("missing config should disable season", err)
	}
	for _, bad := range []string{"[1,1]", "[1,2,1]", "[5,4,0]", "[1000001,2,1]"} {
		if err := os.WriteFile(path, []byte("gold: "+bad), 0600); err != nil {
			t.Fatal(err)
		}
		if c.loadBeastSeason(path) == nil {
			t.Fatal(bad)
		}
	}
}
