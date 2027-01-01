package game

import (
	"context"
	"path/filepath"
	"slices"
	"sync/atomic"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestWeeklyAggregationMondayAndNoDoublePay(t *testing.T) {
	ctx := context.Background()
	path := filepath.Join(t.TempDir(), "weekly.db")
	db, err := store.OpenSQLite(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { db.Close() }()
	p, err := db.Create(ctx, "angler", "hash", 1)
	if err != nil {
		t.Fatal(err)
	}
	c := loadTestContent(t)
	w := &World{players: db, content: c}
	e := &Entity{AccountID: p.ID, Name: p.Username, Class: 1, Level: 1}
	monday := time.Date(2027, 1, 3, 16, 0, 0, 0, time.UTC)
	before := monday.Add(-time.Nanosecond)
	for _, d := range []store.WeeklyScore{{Fish: 275}, {Ore: 2}, {Race: 43021}, {Sprite: 25}, {Fish: 901}, {Race: 39010}, {Ore: 3}, {Race: 40500}, {Sprite: -7}} {
		if err := w.persistWeekly(e, before, d); err != nil {
			t.Fatal(err)
		}
	}
	check := func(key string, want ...store.WeeklyScore) {
		t.Helper()
		rows, err := db.WeeklyScores(key)
		if err != nil || len(rows) != len(want) || len(rows) > 0 && rows[0] != want[0] {
			t.Fatal(key, rows, err)
		}
	}
	r := &Realm{players: db, content: c, log: discardLog()}
	r.settleWeekly(before)
	check("2026-12-28", store.WeeklyScore{ID: p.ID, Name: p.Username, Fish: 1176, Ore: 5, Race: 39010, Sprite: 18})
	check("2027-01-04")
	if err := w.persistWeekly(e, monday, store.WeeklyScore{Fish: 50}); err != nil {
		t.Fatal(err)
	}
	r.settleWeekly(monday)
	check("2026-12-28")
	check("2027-01-04", store.WeeklyScore{ID: p.ID, Name: p.Username, Fish: 50})
	db.Close()
	db, err = store.OpenSQLite(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	r.players = db
	r.settleWeekly(monday.Add(time.Hour))
	mails, err := db.ListMails(ctx, p.ID, 10)
	if err != nil || len(mails) != 4 {
		t.Fatal(err, mails)
	}
	for _, m := range mails {
		if len(m.Attachments) != 1 || m.Attachments[0].Gold != 50000 {
			t.Fatal(m)
		}
	}
}

func TestWeeklyActionHooks(t *testing.T) {
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, filepath.Join(t.TempDir(), "actions.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	p, err := db.Create(ctx, "hero", "hash", 1)
	if err != nil {
		t.Fatal(err)
	}
	w := newWorld("lorencia", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.players = db
	w.content = loadTestContent(t)
	w.content.Fishing.ChestPct = 0
	w.content.Mining.CrystalPct = 100
	e := &Entity{ID: 1, Kind: "player", AccountID: p.ID, Name: p.Username, Class: 1, Level: 60, X: 52, Y: 55}
	w.entities[1] = e
	w.recompute(e, true)
	now := hallMonday(time.Now()).Add(time.Hour)
	w.fish(e, fishingRequest{Action: "cast"}, now)
	w.fish(e, fishingRequest{Action: "reel"}, e.cast.open)
	fish := slices.Max(e.ach.Fishing.Best[:])
	if fish == 0 {
		t.Fatal("no fish")
	}
	if me := w.fishSeasonBoard(p.ID, now)["me"].(store.FishPlace); me.Grams != fish || me.Rank != 1 {
		t.Fatal("season did not record server catch", me)
	}
	e.X, e.Y = 46, 57
	w.mine(e, miningRequest{Action: "mine", ID: 1}, now)
	w.mine(e, miningRequest{Action: "mine", ID: 1}, now)
	ore := e.ach.Mining.Stock[0] + 1
	if me := w.mineSeasonBoard(p.ID, now)["me"].(minePlace); me.Ore != ore || me.Rank != 1 {
		t.Fatal("season must count crystal and exclude failed second mine", me)
	}
	if ore < 2 || e.ach.Mining.Mined != 1 {
		t.Fatal(e.ach.Mining)
	}
	e.X, e.Y = 50, 55
	e.mounts.Owned = 1
	e.mounts.Equipped = 1
	w.ride(e, 1)
	if msg := w.startRace(e, now); msg != "" {
		t.Fatal(msg)
	}
	route := w.content.Race.Route
	for i, gate := range route[1:] {
		e.X, e.Y = gate[0], gate[1]
		w.tickRace(e, now.Add(time.Duration(i+1)*time.Second))
	}
	b := newRankBoard()
	w.realm = &Realm{ranks: b}
	e.sprites = store.Sprites{Active: 1, Levels: [4]int{20}}
	rival := spriteMirror{account: 2, Name: "rival", ID: 2, Level: 1, Points: 21}
	b.mirrors = []spriteMirror{rival, makeMirror(p.ID, e.Name, e.sprites)}
	q := spriteRequest{Action: "duel", ID: rival.ticket()}
	if msg := w.spriteAction(e, q); msg != "" {
		t.Fatal(msg)
	}
	w.spriteAction(e, q)
	rows, err := db.WeeklyScores(hallMonday(now).Format(time.DateOnly))
	want := store.WeeklyScore{ID: p.ID, Name: p.Username, Fish: fish, Ore: ore, Race: (len(route) - 1) * 1000, Sprite: w.content.SpriteArena.Gain}
	if err != nil || len(rows) != 1 || rows[0] != want {
		t.Fatal(rows, want, err)
	}
}

func TestWeeklyTiersTiesAndPersonalRank(t *testing.T) {
	c := loadTestContent(t).Weekly
	var rows []store.WeeklyScore
	for id := 6; id > 0; id-- {
		rows = append(rows, store.WeeklyScore{ID: int64(id), Fish: 100, Race: 7000 - id, Sprite: -1})
	}
	b := weeklyBoards(rows, 6, nil)
	if len(b[0].Top) != 5 || b[0].Me.Rank != 6 || b[2].Me.Rank != 1 || b[2].Top[0].Score != 6994 || len(b[3].Top) != 0 || b[3].Me.Score != -1 {
		t.Fatal(b)
	}
	mails := c.awards("2026-12-28", rows)
	if len(mails) != 10 {
		t.Fatal(mails)
	}
	for i, gold := range []int{50000, 30000, 20000, 10000, 10000} {
		if mails[i].AccountID != int64(i+1) || mails[i+5].AccountID != int64(6-i) || mails[i].Attachments[0].Gold != gold {
			t.Fatal(i, mails)
		}
	}
}
