package game

import (
	"context"
	"encoding/json"
	"path/filepath"
	"sync/atomic"
	"testing"

	"mirserver/internal/store"
)

func TestWardrobeLifecycle(t *testing.T) {
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, filepath.Join(t.TempDir(), "wardrobe.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	acc, err := db.Create(ctx, "fashion", "fixture", 1)
	if err != nil {
		t.Fatal(err)
	}
	w.players = db
	e := &Entity{ID: 1, AccountID: acc.ID, Kind: "player", Class: 1, Name: "fashion", Level: 1}
	w.entities[e.ID] = e
	w.recompute(e, true)
	base := e.Def
	change := func(action string, id int, ok bool) {
		t.Helper()
		if msg := w.changeWardrobe(e, action, id); (msg == "") != ok {
			t.Fatalf("%s %d: %q", action, id, msg)
		}
	}
	change("equip", 1, false)
	change("unlock", 0, false)
	change("unlock", 65, false)
	for i := 1; i <= 3; i++ {
		change("unlock", i, false)
	}
	e.Gold = 100000
	e.ach.CastleWon = true
	e.ach.Unlocked = 1
	for i := 1; i <= 4; i++ {
		change("unlock", i, true)
		change("unlock", i, false)
		if e.Def != base+min(i, 3) {
			t.Fatal(e.Def, base)
		}
	}
	change("equip", 3, true)
	data, err := db.LoadPlayer(ctx, acc.ID)
	if err != nil || data.Achievements.Costumes != 15 || data.Achievements.Costume != 3 || data.Gold != 0 {
		t.Fatal("persistence", err)
	}
	snap := w.snapshots([]int64{1})[0]
	b, _ := json.Marshal(snap)
	var wire struct {
		Appearance struct {
			ID                int
			Tint, Aura, Frame string
		}
	}
	if json.Unmarshal(b, &wire) != nil || wire.Appearance.ID != 3 || wire.Appearance.Tint != "ff4770" || wire.Appearance.Aura != "ff244b" || wire.Appearance.Frame != "ff9baf" {
		t.Fatal(string(b))
	}
	change("equip", 0, true)
	// Rebirth multipliers must not scale the flat collection cap.
	e.Rebirth = 1
	w.recompute(e, false)
	bare := *e
	bare.ach.Costumes = 0
	w.recompute(&bare, false)
	base = bare.Def
	if w.snapshots([]int64{1})[0].Appearance != nil || e.Def != base+3 {
		t.Fatal("clear appearance must preserve collection bonus")
	}
}
