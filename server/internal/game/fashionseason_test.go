package game

import (
	"context"
	"os"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestFashionSeason(t *testing.T) {
	b, reopen := friendFixture(t, 7)
	c := loadTestContent(t)
	w := &World{players: b.db, content: c}
	next := time.Date(2026, 12, 31, 16, 0, 0, 0, time.UTC)
	now := next.Add(-time.Second)
	act := func(id int64, action string, serial int64) fashionResult {
		t.Helper()
		e := &Entity{AccountID: id}
		e.ach.Costumes = 1
		result := w.fashion(e, proto.FashionRequest{Week: hallMonday(now).Format(time.DateOnly), Action: action, Entry: serial, Costume: 1}, now)
		if result.Week == "" {
			t.Fatal(result.Msg)
		}
		return result
	}
	board := func(id int64) map[string]any {
		return w.countSeasonBoard(store.FashionSeason, c.FashionSeason, id, now)
	}
	// Reverse entry order: monthly ties use character ID, not weekly serial.
	third := act(3, "enter", 0).Rows[0].Serial
	second := act(2, "enter", 0).Rows[1].Serial
	first := act(1, "enter", 0).Rows[2].Serial
	act(1, "vote", first)
	act(1, "vote", 9999)
	act(1, "vote", third)
	act(1, "vote", second)
	act(2, "vote", first)
	act(3, "vote", second)
	act(4, "vote", third)
	w.players = reopen().db
	top := board(4)["top"].([]craftPlace)
	if len(top) != 3 || top[0].Name != "user3" || top[0].Count != 2 || top[1].Name != "user1" || top[2].Count != 1 || board(4)["me"].(craftPlace).Rank != 0 {
		t.Fatal(top)
	}
	now = next
	if act(5, "vote", first).Rows[1].Votes != 2 || board(1)["me"].(craftPlace).Count != 1 {
		t.Fatal("month split within week", board(1))
	}
	r := &Realm{players: w.players, content: c, log: discardLog()}
	r.settleFashionSeason(now)
	r.settleFashionSeason(now)
	for i, want := range []int{60000, 30000, 100000, 0} {
		mails, err := w.players.(*store.SQLiteStore).ListMails(context.Background(), int64(i+1), 10)
		if err != nil || want == 0 && len(mails) != 0 || want > 0 && (len(mails) != 1 || mails[0].Attachments[0].Gold != want) {
			t.Fatal(i, mails, err)
		}
	}
	now = next.Add(-time.Second)
	act(6, "vote", second)
	if len(board(2)["top"].([]craftPlace)) != 0 {
		t.Fatal("reopened paid month")
	}
	now = next.AddDate(0, 0, 7)
	r.settleFashion(now)
	entry := act(1, "enter", 0).Rows[0].Serial
	act(2, "vote", entry)
	if board(1)["me"].(craftPlace).Count != 2 {
		t.Fatal("lost previous week")
	}
	gold := c.FashionSeason
	c.FashionSeason = nil
	if act(3, "vote", entry).Voted != entry || board(1) != nil {
		t.Fatal("optional season affected weekly show")
	}
	c.FashionSeason = gold
	if board(1)["me"].(craftPlace).Count != 2 {
		t.Fatal("scored while disabled")
	}
}

func TestFashionSeasonConfig(t *testing.T) {
	var c Content
	path := filepath.Join(t.TempDir(), "fashionseason.yaml")
	if err := c.loadFashionSeason(path); err != nil || len(c.FashionSeason) != 0 {
		t.Fatal(err)
	}
	for _, gold := range []string{"[3,2,1]", "[2,1]", "[3,2,0]", "[1,2,3]", "[1000001,2,1]"} {
		if err := os.WriteFile(path, []byte("gold: "+gold), 0600); err != nil {
			t.Fatal(err)
		}
		if c.loadFashionSeason(path) == nil {
			t.Fatal(gold)
		}
		c.Fashion.Gold = []int{3, 2, 1}
	}
}
