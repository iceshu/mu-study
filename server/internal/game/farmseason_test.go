package game

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestFarmSeason(t *testing.T) {
	b, reopen := friendFixture(t, 4)
	c := loadTestContent(t)
	w := &World{players: b.db, content: c}
	next := time.Date(2027, 1, 1, 0, 0, 0, 0, shanghai).UTC()
	now := next.Add(-time.Nanosecond)
	var players [4]*Entity
	act := func(e *Entity, action string, plot int, peer string, at time.Time, want bool) {
		t.Helper()
		reply, ok := w.farmReply(b, e, farmRequest{Action: action, Plot: plot, Peer: peer, Seed: 1}, at)
		if ok != want {
			t.Fatal(action, reply)
		}
	}
	for i := range players {
		e := &Entity{AccountID: int64(i + 1), Name: fmt.Sprintf("user%d", i+1), Class: 1, Level: 1}
		players[i] = e
		e.ach.Garden.Seeds[0] = 4
		for j := 0; j < 4; j++ {
			act(e, "plant", j, "", now.Add(-time.Hour), true)
		}
		act(e, "harvest", 0, "", now.Add(-time.Hour), false)
	}
	b.action(1, "request", "user2", "", now)
	b.action(2, "accept", "user1", "", now)
	act(players[1], "steal", 0, "user1", now, true)
	for i, n := range []int{2, 3, 2, 1} {
		for j := 0; j < n; j++ {
			act(players[i], "harvest", j, "", now, true)
		}
		act(players[i], "harvest", 0, "", now, false)
	}
	b = reopen()
	w.players = b.db
	board := w.farmSeasonBoard(4, now)
	top := board["top"].([]craftPlace)
	if board["month"] != "2026-12" || len(top) != 3 || top[0].Name != "user2" || top[0].Count != 3 || top[1].Name != "user1" || top[1].Count != 2 || board["me"].(craftPlace).Rank != 4 {
		t.Fatal(board)
	}
	act(players[3], "harvest", 1, "", next, true)
	r := &Realm{players: b.db, content: c, log: discardLog()}
	r.settleFarmSeason(next)
	act(players[3], "harvest", 2, "", now, true)
	r.settleFarmSeason(next.Add(time.Hour))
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
	if w.farmSeasonBoard(4, next)["me"].(craftPlace).Count != 1 || len(w.farmSeasonBoard(4, now)["top"].([]craftPlace)) != 0 {
		t.Fatal("month isolation")
	}
}

func TestFarmSeasonConfig(t *testing.T) {
	c := loadTestContent(t)
	path := filepath.Join(t.TempDir(), "farmseason.yaml")
	for _, bad := range []string{"[1,1]", "[1,2,1]", "[5,4,0]", "[1000001,2,1]"} {
		if err := os.WriteFile(path, []byte("gold: "+bad), 0600); err != nil {
			t.Fatal(err)
		}
		if c.loadFarmSeason(path) == nil {
			t.Fatal(bad)
		}
	}
}
