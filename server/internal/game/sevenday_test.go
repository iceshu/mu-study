package game

import (
	"context"
	"encoding/json"
	"os"
	"path/filepath"
	"sync/atomic"
	"testing"
	"time"

	"mirserver/internal/store"
)

func sevenWorld(t *testing.T) *World {
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	return w
}
func TestSevenUnlockAndRetroactive(t *testing.T) {
	w := sevenWorld(t)
	now := time.Date(2026, 12, 31, 15, 59, 59, 0, time.UTC)
	e := &Entity{Level: 30, Kind: "player", AccountID: 1}
	e.ach.SevenStart = now.Unix()
	e.ach.Kills = 400
	e.Inv[0] = Item{TplID: 1, Level: 5, Count: 1, Exc: []string{upgradeCode("gem", w.content.Gems.Colors[0].First)}}
	e.mounts.Owned = 2
	e.sprites.Levels[2] = 1
	w.observeSeven(e)
	if p := w.sevenProgress(e, now); p.Day != 1 || p.Ready != 11 || p.Counts[18] != 1 || p.Counts[7] != 1 || p.Counts[11] != 1 {
		t.Fatal(p)
	}
	if w.claimSeven(e, 5, now) == "" || w.claimSeven(e, 29, now) == "" || w.claimSeven(e, 36, now) == "" {
		t.Fatal("early claim")
	}
	now = now.Add(time.Second)
	if sevenDay(e.ach.SevenStart, now) != 2 || w.claimSeven(e, 5, now) != "" {
		t.Fatal("Shanghai midnight")
	}
	if sevenDay(e.ach.SevenStart, now.AddDate(0, 1, 0)) != 7 {
		t.Fatal("legacy age")
	}
	w.players = failingBagStore{store.NewMemory()}
	gold, flags := e.Gold, e.ach.SevenClaims
	if w.claimSeven(e, 1, now) == "" || gold != e.Gold || flags != e.ach.SevenClaims {
		t.Fatal("failed save leaked")
	}
}
func TestSevenClaimOnceAndGrand(t *testing.T) {
	w := sevenWorld(t)
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, filepath.Join(t.TempDir(), "seven.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	a, err := db.Create(ctx, "newbie", "fixture", 1)
	if err != nil {
		t.Fatal(err)
	}
	c, err := db.SelectCharacter(a.ID, a.ID)
	if err != nil || c.Created <= 0 {
		t.Fatal(c, err)
	}
	w.players = db
	now := time.Unix(c.Created, 0).AddDate(0, 0, 7)
	e := &Entity{ID: 1, Kind: "player", AccountID: c.ID, Level: 35, Class: 1, Name: c.Name}
	e.ach = store.Achievements{SevenStart: c.Created, Kills: 400, Bosses: 3, Enhance: 5, Wins: 1, Trades: 1, Contribution: 10, Clears: 1, Signs: 7, Earned: 50000, Socketed: true, HasFriend: true}
	e.tower.Best = 10
	e.mounts.Owned = 1
	e.sprites.Levels[0] = 1
	w.recompute(e, true)
	for id := 1; id <= 36; id++ {
		if id == 35 && w.claimSeven(e, 36, now) == "" {
			t.Fatal("missing day")
		}
		before := e.Gold
		if msg := w.claimSeven(e, id, now); msg != "" {
			t.Fatal(id, msg)
		}
		g, _ := w.content.Seven.goal(id)
		if w.claimSeven(e, id, now) == "" || e.Gold != before+g.Gold {
			t.Fatal("claim once", id)
		}
	}
	data, err := db.LoadPlayer(ctx, c.ID)
	if err != nil {
		t.Fatal(err)
	}
	w.applyPlayerData(e, data)
	gems := 0
	for _, it := range e.Inv {
		if it.TplID == tplBless {
			gems += it.Count
		}
	}
	if gems != 12 || w.claimSeven(e, 36, now) == "" || w.sevenProgress(e, now).Ready != 0 || w.equipTitle(e, sevenTitle) != "" || w.title(e.ach).Title != "七曜先锋" {
		t.Fatal(gems, e.ach)
	}
}
func TestSevenWire(t *testing.T) {
	w := sevenWorld(t)
	now := time.Now()
	e := &Entity{Level: 19, Gold: 25000}
	e.ach.SevenStart = now.AddDate(0, 0, -3).Unix()
	e.ach.SevenClaims = (1 << 12) - 1 | 7<<28 | 1<<12
	e.ach.Wins = 1
	e.ach.Signs = 3
	p := w.sevenProgress(e, now)
	state := w.content.Seven.state(p, "")
	blob, err := json.Marshal(state)
	if err != nil {
		t.Fatal(err)
	}
	var wire struct {
		Rows []struct {
			ID, Gold int
			Name     string
		}
	}
	if json.Unmarshal(blob, &wire) != nil || len(wire.Rows) != 36 || wire.Rows[35].Gold != 50000 || wire.Rows[13].Name == "" {
		t.Fatal(string(blob))
	}
	if out := os.Getenv("SEVEN_FIXTURE"); out != "" {
		if err := os.WriteFile(out, blob, 0600); err != nil {
			t.Fatal(err)
		}
	}
}
