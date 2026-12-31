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

func TestWallSeason(t *testing.T) {
	b, reopen := friendFixture(t, 6)
	c := loadTestContent(t)
	w := &World{players: b.db, content: c}
	rules, err := LoadWallRules("../../configs/wall.yaml")
	if err != nil {
		t.Fatal(err)
	}
	next := time.Date(2026, 12, 31, 16, 0, 0, 0, time.UTC)
	now := next.Add(-time.Second)
	act := func(id int64, action string, post int64, valid bool) int64 {
		t.Helper()
		u := store.PlayerData{AccountID: id, Name: fmt.Sprintf("user%d", id), Level: 10, Gold: 100000}
		state, gold, err := b.db.Wall(rules, store.WallRequest{Action: action, Text: "出发", ID: post}, u, now.In(shanghai), len(c.WallSeason) > 0)
		if err != nil || (state.Msg == "") != valid || (gold < u.Gold) != valid {
			t.Fatal(state, err, gold)
		}
		return state.Rows[0].ID
	}
	board := func(id int64) map[string]any { return w.countSeasonBoard(store.WallSeason, c.WallSeason, id, now) }
	a := act(3, "post", 0, true)
	d := act(3, "post", 0, true)
	second := act(2, "post", 0, true)
	first := act(1, "post", 0, true)
	act(3, "like", a, false)
	act(4, "like", 9999, false)
	act(4, "like", a, true)
	act(4, "like", a, false)
	act(4, "like", d, true)
	act(4, "like", second, true)
	act(4, "like", first, true)
	b = reopen()
	w.players = b.db
	top := board(4)["top"].([]craftPlace)
	if len(top) != 3 || top[0].Name != "user3" || top[0].Count != 2 || top[1].Name != "user1" || top[2].Name != "user2" || top[2].Count != 1 || board(4)["me"].(craftPlace).Rank != 0 {
		t.Fatal(top)
	}
	now = next
	act(5, "like", a, true)
	awards := c.WallSeason
	c.WallSeason = nil
	act(6, "like", a, true)
	if board(3) != nil {
		t.Fatal("disabled board")
	}
	c.WallSeason = awards
	rules.DailyPosts = 50
	for i := 0; i < 50; i++ {
		act(5, "post", 0, true)
	}
	act(2, "like", a, false)
	r := &Realm{players: b.db, content: c, log: discardLog()}
	r.settleWallSeason(now)
	r.settleWallSeason(now)
	for i, want := range []int{60000, 30000, 100000, 0} {
		mails, err := b.db.ListMails(context.Background(), int64(i+1), 10)
		if err != nil || want == 0 && len(mails) != 0 || want > 0 && (len(mails) != 1 || mails[0].Attachments[0].Gold != want) {
			t.Fatal(i, mails, err)
		}
	}
	if board(3)["me"].(craftPlace).Count != 1 {
		t.Fatal(board(3))
	}
}

func TestWallSeasonConfig(t *testing.T) {
	var c Content
	path := filepath.Join(t.TempDir(), "wallseason.yaml")
	if err := c.loadWallSeason(path); err != nil || len(c.WallSeason) != 0 {
		t.Fatal(err)
	}
	for _, gold := range []string{"[2,1]", "[3,2,0]", "[1,2,3]", "[1000001,2,1]"} {
		if err := os.WriteFile(path, []byte("gold: "+gold), 0600); err != nil {
			t.Fatal(err)
		}
		if c.loadWallSeason(path) == nil {
			t.Fatal(gold)
		}
	}
}
