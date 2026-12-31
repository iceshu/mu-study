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

func TestSpriteSeason(t *testing.T) {
	b, reopen := friendFixture(t, 4)
	c := loadTestContent(t)
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.players, w.content = b.db, c

	next := time.Date(2027, 1, 1, 0, 0, 0, 0, shanghai).UTC()
	now := next.Add(-time.Nanosecond)
	var players [4]*Entity
	boardAt := func(at time.Time) map[string]any {
		return w.countSeasonBoard(store.SpriteSeason, c.SpriteSeason, players[3].AccountID, at)
	}
	w.realm = &Realm{ranks: newRankBoard()}
	act := func(e *Entity, at time.Time, win bool) {
		t.Helper()
		rival := spriteMirror{account: 99, Name: "mirror", ID: 2, Level: 1}
		e.sprites.Active, e.sprites.Levels[0] = 1, 20
		if !win {
			e.sprites.Levels[0], rival.Level = 1, 20
		}
		w.realm.ranks.mirrors = []spriteMirror{rival}
		q := spriteRequest{Action: "duel", ID: rival.ticket(), Level: e.sprites.Arena.Serial}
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
	r.settleSpriteSeason(next)
	act(players[3], now, true)
	r.settleSpriteSeason(next.Add(time.Hour))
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

func TestSpriteSeasonConfig(t *testing.T) {
	c := loadTestContent(t)
	path := filepath.Join(t.TempDir(), "spriteseason.yaml")
	optional := Content{SpriteArena: c.SpriteArena}
	if err := optional.loadSpriteSeason(path); err != nil || len(optional.SpriteSeason) != 0 {
		t.Fatal("missing config should disable season", err)
	}
	for _, bad := range []string{"[1,1]", "[1,2,1]", "[5,4,0]", "[1000001,2,1]"} {
		if err := os.WriteFile(path, []byte("gold: "+bad), 0600); err != nil {
			t.Fatal(err)
		}
		if c.loadSpriteSeason(path) == nil {
			t.Fatal(bad)
		}
	}
}
