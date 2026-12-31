package store

import (
	"context"
	"path/filepath"
	"testing"
	"time"
)

func TestWall(t *testing.T) {
	ctx := context.Background()
	s, err := OpenSQLite(ctx, filepath.Join(t.TempDir(), "wall.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer s.Close()
	user := func(name string) PlayerData {
		a, err := s.Create(ctx, name, "hash", 1)
		if err != nil {
			t.Fatal(err)
		}
		return PlayerData{AccountID: a.ID, Name: name, Level: 10, Gold: 1000}
	}
	a, b := user("Alice"), user("Bob")
	r := WallRules{PostGold: 100, LikeGold: 10, DailyPosts: 3, DailyLikes: 2, MaxChars: 10, Blocked: []string{"外挂", "http"}}
	now := time.Date(2026, 1, 1, 23, 59, 0, 0, time.UTC)
	run := func(u *PlayerData, q WallRequest, cost int) WallState {
		t.Helper()
		state, gold, err := s.Wall(r, q, *u, now, false)
		if err != nil || gold != u.Gold-cost || (state.Msg != "") != (cost == 0 && q.Action != "info") {
			t.Fatalf("%+v: %+v gold=%d err=%v", q, state, gold, err)
		}
		u.Gold = gold
		return state
	}
	for _, bad := range []string{" ", "...", "12345678901", "外 . 挂", "ＨTtP", "a\nb", "外\u200b挂"} {
		run(&a, WallRequest{Action: "post", Text: bad}, 0)
	}
	post := WallRequest{Action: "post", Text: "  组队出发！ "}
	for i := 1; i <= 3; i++ {
		st := run(&a, post, 100)
		if st.Posts != i || len(st.Rows) != i || st.Rows[0].Text != "组队出发！" || !st.Rows[0].Mine {
			t.Fatal(st)
		}
	}
	run(&a, post, 0)
	like := WallRequest{Action: "like", ID: 3}
	run(&a, like, 0)
	run(&b, WallRequest{Action: "like", ID: 99}, 0)
	st := run(&b, like, 10)
	if !st.Rows[0].Liked || st.Rows[0].Likes != 1 || st.Rows[0].Mine {
		t.Fatal(st)
	}
	run(&b, like, 0)
	like.ID = 2
	run(&b, like, 10)
	like.ID = 1
	run(&b, like, 0)
	now = now.Add(time.Minute)
	run(&b, like, 10)
	run(&a, post, 100)
	st = run(&a, WallRequest{Action: "info"}, 0)
	if st.Posts != 1 || st.Rows[1].Likes != 1 {
		t.Fatal(st)
	}
	for _, u := range []PlayerData{a, b} {
		loaded, err := s.LoadPlayer(ctx, u.AccountID)
		if err != nil || loaded.Gold != u.Gold {
			t.Fatalf("persisted gold %d, want %d: %v", loaded.Gold, u.Gold, err)
		}
	}
	b.Gold = 1
	run(&b, post, 0)
	like.ID = 4
	run(&b, like, 0)

	// Eviction must not restore quota or leave likes behind.
	r.PostGold, r.DailyPosts = 1, 50
	for i := 0; i < 49; i++ {
		st = run(&a, post, 1)
	}
	run(&a, post, 0)
	var n int
	if err := s.db.QueryRow(`SELECT count(*) FROM wall_likes`).Scan(&n); err != nil || n != 0 || len(st.Rows) != 50 || st.Rows[49].ID != 4 {
		t.Fatalf("retention: likes=%d rows=%d err=%v", n, len(st.Rows), err)
	}
}
