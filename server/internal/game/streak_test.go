package game

import (
	"context"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestStreakBoard(t *testing.T) {
	r := newTestRealm(t)
	db := store.NewMemory()
	for i, best := range []int{0, 2, 8, 8, 3, 5, 1} {
		row := store.PlayerData{AccountID: int64(i + 1), Name: string(rune('a' + i)), Streak: store.StreakProgress{Best: best}}
		if err := db.SavePlayer(context.Background(), row); err != nil {
			t.Fatal(err)
		}
	}
	r.players = db
	r.refreshRankSnapshot()
	r.ranks.mu.RLock()
	defer r.ranks.mu.RUnlock()
	b := r.ranks.streak
	if len(b) != 5 || b[0].Name != "c" || b[1].Rank != 1 || b[2].Rank != 3 || b[4].Best != 2 || len(r.ranks.tower) != 0 {
		t.Fatalf("bad streak board: %+v", b)
	}
}

func TestStreakFirstWinAndRewards(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	e := &Entity{Kind: "player", Level: 1, Class: 1}
	now := time.Date(2026, 12, 29, 15, 59, 0, 0, time.UTC)
	play := func(win bool, current, best, gold int) {
		t.Helper()
		w.settleStreak(e, win, now)
		if e.streak.Current != current || e.streak.Best != best || e.Gold != gold || e.ach.Earned != gold {
			t.Fatalf("progress=%+v gold=%d earned=%d", e.streak, e.Gold, e.ach.Earned)
		}
	}
	play(true, 1, 1, 3000)
	play(true, 2, 2, 3000)
	now = now.Add(time.Minute) // Shanghai midnight: first win stacks with milestone.
	play(true, 3, 3, 8000)
	play(false, 0, 3, 8000)
	play(true, 1, 3, 8000)
	play(true, 2, 3, 8000)
	play(true, 3, 3, 10000)
	play(true, 4, 4, 10000)
	play(true, 5, 5, 15000)
	for i := 6; i < 10; i++ {
		play(true, i, i, 15000)
	}
	play(true, 10, 10, 27000)
	play(true, 11, 11, 27000)
}
