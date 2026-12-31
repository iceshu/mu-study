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

func TestWarSeason(t *testing.T) {
	b, reopen := friendFixture(t, 5)
	c := loadTestContent(t)
	r := &Realm{players: b.db, mails: b.db, content: c, log: discardLog()}
	w := &World{realm: r, players: b.db, content: c, war: &guildWar{score: map[int64]int{}}}
	next := time.Date(2027, 1, 31, 16, 0, 0, 0, time.UTC)
	now := next.Add(-time.Second)
	w.war.start, w.war.end = now.AddDate(0, 0, -8), next.Add(time.Minute)
	w.war.cfg.Kill = 10
	foe := &Entity{warGuild: 2, AccountID: 5}
	kill := func(id int64, at time.Time) { w.notePlayerKill(&Entity{AccountID: id, warGuild: 1}, foe, at) }
	w.war.cfg.Slots = 8
	kill(1, now) // siege has a separate board
	w.war.cfg.Slots = 0
	kill(1, w.war.end)
	foe.warGuild = 1
	kill(1, now)
	foe.warGuild = 2
	board := func(id int64) map[string]any { return w.countSeasonBoard(store.WarSeason, c.WarSeason, id, now) }
	kill(3, now.AddDate(0, 0, -7))
	for _, id := range []int64{4, 3, 2, 1} {
		kill(id, now)
	}
	b = reopen()
	w.players, r.players, r.mails = b.db, b.db, b.db
	top := board(4)["top"].([]craftPlace)
	if len(top) != 3 || top[0].Name != "user3" || top[0].Count != 2 || top[1].Name != "user1" || top[2].Name != "user2" || board(4)["me"].(craftPlace).Rank != 4 || board(5)["me"].(craftPlace).Rank != 0 {
		t.Fatal(board(4))
	}
	now = next
	kill(3, now)
	gold := c.WarSeason
	c.WarSeason = nil
	kill(1, now)
	if board(1) != nil {
		t.Fatal("disabled")
	}
	c.WarSeason = gold
	r.settleWarSeason(now)
	r.settleWarSeason(now)
	for i, want := range []int{60000, 30000, 100000, 0, 0} {
		mails, err := b.db.ListMails(context.Background(), int64(i+1), 10)
		if err != nil {
			t.Fatal(err)
		}
		got := 0
		for _, m := range mails {
			got += m.Attachments[0].Gold
		}
		if got != want {
			t.Fatal(i, mails)
		}
	}
	if board(3)["me"].(craftPlace).Count != 1 || board(1)["me"].(craftPlace).Rank != 0 {
		t.Fatal(board(1))
	}
}
func TestWarSeasonConfig(t *testing.T) {
	var c Content
	path := filepath.Join(t.TempDir(), "warseason.yaml")
	if err := c.loadWarSeason(path); err != nil || len(c.WarSeason) != 0 {
		t.Fatal(err)
	}
	for _, gold := range []string{"[2,1]", "[3,2,0]", "[1,2,3]", "[1000001,2,1]"} {
		if err := os.WriteFile(path, []byte(fmt.Sprintf("gold: %s", gold)), 0600); err != nil {
			t.Fatal(err)
		}
		if c.loadWarSeason(path) == nil {
			t.Fatal(gold)
		}
	}
}
