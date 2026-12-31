package game

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestTrustSeasonLoginAndMail(t *testing.T) {
	b, reopen := friendFixture(t, 4)
	c := loadTestContent(t)
	w := &World{players: b.db, content: c, rnd: alwaysLow}
	next := time.Date(2027, 1, 1, 0, 0, 0, 0, shanghai).UTC()
	now := next.Add(-time.Hour)
	board := func(at time.Time) map[string]any {
		return w.countSeasonBoard(store.TrustSeason, c.TrustSeason, 4, at)
	}
	login := func(e *Entity, at time.Time) {
		t.Helper()
		if err := w.bankOffline(e, at); err != nil {
			t.Fatal(err)
		}
	}
	for i, mask := range []int{7, 7, 3, 2} {
		e := &Entity{AccountID: int64(i + 1), Name: fmt.Sprintf("user%d", i+1), Kind: "player", Class: 1, Level: 80, Gold: 300, lastSeen: now.Add(-time.Hour).Unix()}
		e.ach.Trust = store.Trust{Mask: mask, Fee: 100}
		if i == 1 { // Only user2 can complete the tower sweep.
			e.tower.Best = 3
		}
		login(e, now)
		login(e, now.Add(30*time.Minute))
	}
	b = reopen()
	w.players = b.db
	old := board(now)
	top := old["top"].([]craftPlace)
	me := old["me"].(craftPlace)
	if old["month"] != "2026-12" || len(top) != 3 || top[0].Name != "user2" || top[0].Count != 3 || top[1].Name != "user1" || top[1].Count != 2 || top[2].Count != 2 || me.Rank != 4 || me.Count != 1 {
		t.Fatal(old)
	}
	e := &Entity{AccountID: 4, Kind: "player"}
	if ok, err := w.loadPlayerInto(e); !ok || err != nil || e.ach.Trust.Paid != 100 {
		t.Fatal("checkpoint", err, e.ach.Trust)
	}
	login(e, next)
	login(e, next.Add(24*time.Hour))
	r := &Realm{players: b.db, content: c, log: discardLog()}
	r.settleTrustSeason(next)
	r.settleTrustSeason(next.Add(time.Hour))
	for i, gold := range []int{60000, 100000, 30000, 0} {
		m, err := b.db.ListMails(context.Background(), int64(i+1), 10)
		if err != nil || (gold == 0 && len(m) != 0) || (gold != 0 && (len(m) != 1 || len(m[0].Attachments) != 1 || m[0].Attachments[0].Gold != gold)) {
			t.Fatal(i, m, err)
		}
	}
	if board(next)["me"].(craftPlace).Count != 2 || len(board(now)["top"].([]craftPlace)) != 0 {
		t.Fatal(board(next), board(now))
	}
}

func TestTrustSeasonConfig(t *testing.T) {
	var c Content
	path := filepath.Join(t.TempDir(), "trustseason.yaml")
	if err := c.loadTrustSeason(path); err != nil || len(c.TrustSeason) != 0 {
		t.Fatal("optional config", err)
	}
	for _, bad := range []string{"[1,1]", "[1,2,1]", "[5,4,0]", "[1000001,2,1]"} {
		if err := os.WriteFile(path, []byte("gold: "+bad), 0600); err != nil {
			t.Fatal(err)
		}
		if c.loadTrustSeason(path) == nil {
			t.Fatal(bad)
		}
	}
}
