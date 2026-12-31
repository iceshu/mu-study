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

func TestRaidSeason(t *testing.T) {
	b, reopen := friendFixture(t, 5)
	c := loadTestContent(t)
	r := &Realm{players: b.db, mails: b.db, content: c, log: discardLog()}
	w := &World{realm: r, players: b.db, content: c, dungeon: &dungeonRun{raid: &c.TeamRaid}}
	next := time.Date(2027, 1, 31, 16, 0, 0, 0, time.UTC)
	now := next.Add(-time.Second)
	clear := func(id int64, at time.Time) {
		t.Helper()
		e := &Entity{AccountID: id}
		if msg := w.raidReward(e, at); msg != "团队通关 · 本周战利品已寄至邮箱" {
			t.Fatal(msg)
		}
		if msg := w.raidReward(e, at); msg != "本周已领取" {
			t.Fatal(msg)
		}
	}
	board := func(id int64) map[string]any { return w.countSeasonBoard(store.RaidSeason, c.RaidSeason, id, now) }
	clear(3, now.AddDate(0, 0, -7))
	for _, id := range []int64{4, 3, 2, 1} {
		clear(id, now)
	}
	b = reopen()
	w.players, r.players, r.mails = b.db, b.db, b.db
	top := board(4)["top"].([]craftPlace)
	if len(top) != 3 || top[0].Name != "user3" || top[0].Count != 2 || top[1].Name != "user1" || top[2].Name != "user2" || board(4)["me"].(craftPlace).Rank != 4 || board(5)["me"].(craftPlace).Rank != 0 {
		t.Fatal(board(4))
	}
	now = next
	clear(3, now)
	gold := c.RaidSeason
	c.RaidSeason = nil
	clear(1, now)
	if board(1) != nil {
		t.Fatal("disabled")
	}
	c.RaidSeason = gold
	r.settleRaidSeason(now)
	r.settleRaidSeason(now)
	for i, want := range []int{60000, 30000, 100000, 0, 0} {
		mails, err := b.db.ListMails(context.Background(), int64(i+1), 10)
		if err != nil {
			t.Fatal(err)
		}
		got := 0
		for _, m := range mails {
			if m.Title != "王冠战利品" {
				got += m.Attachments[0].Gold
			}
		}
		if got != want {
			t.Fatal(i, mails)
		}
	}
	if board(3)["me"].(craftPlace).Count != 1 || board(1)["me"].(craftPlace).Rank != 0 {
		t.Fatal(board(1))
	}
}
func TestRaidSeasonConfig(t *testing.T) {
	var c Content
	path := filepath.Join(t.TempDir(), "raidseason.yaml")
	if err := c.loadRaidSeason(path); err != nil || len(c.RaidSeason) != 0 {
		t.Fatal(err)
	}
	for _, gold := range []string{"[2,1]", "[3,2,0]", "[1,2,3]", "[1000001,2,1]"} {
		if err := os.WriteFile(path, []byte(fmt.Sprintf("gold: %s", gold)), 0600); err != nil {
			t.Fatal(err)
		}
		if c.loadRaidSeason(path) == nil {
			t.Fatal(gold)
		}
	}
}
