package game

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"sync/atomic"
	"testing"
	"time"
)

func TestVaultSeason(t *testing.T) {
	b, reopen := friendFixture(t, 4)
	c := loadTestContent(t)
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.players, w.content = b.db, c
	c.Heist.Daily = 3
	next := time.Date(2027, 1, 1, 0, 0, 0, 0, shanghai).UTC()
	now := next.Add(-time.Nanosecond)
	var players [4]*Entity
	boardAt := func(at time.Time) map[string]any {
		return w.heist(players[3], heistRequest{Action: "season"}, at)["season"].(map[string]any)
	}
	act := func(e *Entity, at time.Time) {
		t.Helper()
		info := w.heist(e, heistRequest{Action: "info"}, at)
		q := heistRequest{Action: "start", Day: dailyDate(at), Played: info["played"].(int)}
		if out := w.heist(e, q, at); out["step"] != 1 {
			t.Fatal(out)
		}
		q.Played++
		q.Action = "bypass"
		for step := 1; step <= 3; step++ {
			q.Step = step
			out := w.heist(e, q, at)
			if out["step"] != (step+1)%4 || (out["gain"] != nil) != (step == 3) {
				t.Fatal(out)
			}
		}
		if out := w.heist(e, q, at); out["gain"] != nil || out["msg"] == "" {
			t.Fatal(out)
		}
	}
	for i, n := range []int{2, 3, 2, 1} {
		e := &Entity{AccountID: int64(i + 1), Name: fmt.Sprintf("user%d", i+1), Class: 1, Level: 1}
		players[i] = e
		for j := 0; j < n; j++ {
			act(e, now)
		}
	}
	b = reopen()
	w.players = b.db
	board := boardAt(now)
	top := board["top"].([]craftPlace)
	if board["month"] != "2026-12" || len(top) != 3 || top[0].Name != "user2" || top[0].Count != 3 || top[1].Name != "user1" || top[1].Count != 2 || board["me"].(craftPlace).Rank != 4 {
		t.Fatal(board)
	}
	act(players[3], next)
	r := &Realm{players: b.db, content: c, log: discardLog()}
	r.settleVaultSeason(next)
	act(players[3], now)
	r.settleVaultSeason(next.Add(time.Hour))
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

func TestVaultSeasonConfig(t *testing.T) {
	c := loadTestContent(t)
	path := filepath.Join(t.TempDir(), "vaultseason.yaml")
	for _, bad := range []string{"[1,1]", "[1,2,1]", "[5,4,0]", "[1000001,2,1]"} {
		if err := os.WriteFile(path, []byte("gold: "+bad), 0600); err != nil {
			t.Fatal(err)
		}
		if c.loadVaultSeason(path) == nil {
			t.Fatal(bad)
		}
	}
}
