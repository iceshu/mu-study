package game

import (
	"context"
	"fmt"
	"testing"

	"mirserver/internal/store"
)

func TestRankRewardPreview(t *testing.T) {
	r := &Realm{ranks: newRankBoard(), content: &Content{Hall: HallConfig{History: 2, Gold: 43210}}}
	if got := r.rankResult(); got.HallGold != 43210 || got.ServerNow <= 0 || got.Updated != 0 {
		t.Fatalf("expected configured reward and live clock even on cold snapshot: %+v", got)
	}
}

func TestBuildLevelBoardSortAndTies(t *testing.T) {
	cands := []rankCandidate{
		{AccountID: 1, Name: "zeta", Level: 10, Exp: 50, Class: 1},
		{AccountID: 2, Name: "alpha", Level: 20, Exp: 1, Class: 2},
		{AccountID: 3, Name: "beta", Level: 20, Exp: 1, Class: 3}, // tie with alpha
		{AccountID: 4, Name: "mid", Level: 15, Exp: 999, Class: 1},
		{AccountID: 5, Name: "low", Level: 5, Exp: 0, Class: 2},
		{AccountID: 6, Name: "also20", Level: 20, Exp: 0, Class: 1},
	}
	got := buildLevelBoard(cands, 50)
	wantOrder := []string{"alpha", "beta", "also20", "mid", "zeta", "low"}
	wantRank := []int{1, 1, 3, 4, 5, 6}
	if len(got) != len(wantOrder) {
		t.Fatalf("len %d want %d: %+v", len(got), len(wantOrder), got)
	}
	for i := range wantOrder {
		if got[i].Name != wantOrder[i] || got[i].Rank != wantRank[i] {
			t.Fatalf("row %d got %+v want name=%s rank=%d", i, got[i], wantOrder[i], wantRank[i])
		}
	}
	if got[0].Level != 20 || got[0].Exp != 1 || got[1].Level != 20 || got[1].Exp != 1 {
		t.Fatalf("tie payload %+v %+v", got[0], got[1])
	}
}

func TestBuildLevelBoardLimitTop50(t *testing.T) {
	cands := make([]rankCandidate, 0, 60)
	for i := range 60 {
		cands = append(cands, rankCandidate{
			AccountID: int64(i + 1),
			Name:      fmt.Sprintf("p%02d", i),
			Level:     i + 1,
			Exp:       i,
			Class:     1,
		})
	}
	got := buildLevelBoard(cands, rankBoardLimit)
	if len(got) != rankBoardLimit {
		t.Fatalf("len %d", len(got))
	}
	if got[0].Name != "p59" || got[0].Level != 60 || got[0].Rank != 1 {
		t.Fatalf("top %+v", got[0])
	}
	if got[49].Rank != 50 || got[49].Level != 11 {
		t.Fatalf("50th %+v", got[49])
	}
}

func TestBuildLevelBoardEmpty(t *testing.T) {
	if got := buildLevelBoard(nil, 50); len(got) != 0 {
		t.Fatalf("nil -> %+v", got)
	}
	if got := buildLevelBoard([]rankCandidate{{Name: "x", Level: 1}}, 0); len(got) != 0 {
		t.Fatalf("limit 0 -> %+v", got)
	}
}

func TestMergeOnlineOverridesPersisted(t *testing.T) {
	base := []rankCandidate{{AccountID: 1, Name: "hero", Level: 10, Exp: 1, Class: 1}}
	online := []rankCandidate{
		{AccountID: 1, Name: "hero", Level: 12, Exp: 40, Class: 1},
		{AccountID: 2, Name: "new", Level: 3, Exp: 0, Class: 2},
	}
	got := mergeOnline(base, online)
	byID := map[int64]rankCandidate{}
	for _, c := range got {
		byID[c.AccountID] = c
	}
	if byID[1].Level != 12 || byID[1].Exp != 40 {
		t.Fatalf("online overlay %+v", byID[1])
	}
	if byID[2].Name != "new" {
		t.Fatalf("missing online-only %+v", byID)
	}
}

func TestRankSnapshotFromStoreMatchesDB(t *testing.T) {
	r := newTestRealm(t)
	db := store.NewMemory()
	ctx := context.Background()
	rows := []store.PlayerData{
		{AccountID: 1, Name: "a", Class: 1, Level: 30, Exp: 10},
		{AccountID: 2, Name: "b", Class: 2, Level: 30, Exp: 10}, // tie
		{AccountID: 3, Name: "c", Class: 3, Level: 40, Exp: 0, Power: 5000},
		{AccountID: 4, Name: "d", Class: 1, Level: 5, Exp: 99},
	}
	for _, row := range rows {
		if err := db.SavePlayer(ctx, row); err != nil {
			t.Fatal(err)
		}
	}
	r.players = db
	r.refreshRankSnapshot()
	res := r.rankResult()
	if !res.OK || len(res.Entries) != 4 {
		t.Fatalf("result %+v", res)
	}
	if res.Entries[0].Name != "c" || res.Entries[0].Rank != 1 || res.Entries[0].Level != 40 || res.Entries[0].Class != 3 || res.Entries[0].Power != 5000 {
		t.Fatalf("top %+v", res.Entries[0])
	}
	if res.Entries[1].Rank != 2 || res.Entries[2].Rank != 2 {
		t.Fatalf("tie ranks %+v %+v", res.Entries[1], res.Entries[2])
	}
	if res.Entries[1].Name != "a" || res.Entries[2].Name != "b" {
		t.Fatalf("tie order %+v %+v", res.Entries[1], res.Entries[2])
	}
	if res.Entries[3].Name != "d" || res.Entries[3].Rank != 4 {
		t.Fatalf("last %+v", res.Entries[3])
	}
	// Board must match what ListPlayers returns after the same sort rules.
	listed, err := db.ListPlayers(ctx)
	if err != nil {
		t.Fatal(err)
	}
	want := buildLevelBoard(candidatesFromPlayers(listed), rankBoardLimit)
	if len(want) != len(res.Entries) {
		t.Fatalf("db board %d snap %d", len(want), len(res.Entries))
	}
	for i := range want {
		if want[i] != res.Entries[i] {
			t.Fatalf("row %d db=%+v snap=%+v", i, want[i], res.Entries[i])
		}
	}
	if res.Updated == 0 {
		t.Fatal("updated unset")
	}
}
