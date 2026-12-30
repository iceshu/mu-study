package game

import (
	"os"
	"path/filepath"
	"sync/atomic"
	"testing"
)

func TestTitleWallOwnershipAndWear(t *testing.T) {
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	e := &Entity{ID: 1, Kind: "player", Level: 1, Class: 1}
	w.recompute(e, true)
	base := e.Def
	// Two titles, one ordinary achievement and a reserved bit.
	e.ach.Unlocked = 7 | 1<<63
	if wall := w.titleWall(e); wall.Total != 31 || wall.Owned != 2 || wall.Defense != 0 {
		t.Fatal(wall)
	}
	e.ach.Kills = 100
	w.grantAchievements(e)
	if wall := w.titleWall(e); wall.Owned != 3 || wall.Defense != 2 || e.Def != base+2 {
		t.Fatal("tier not applied on grant", wall, e.Def, base)
	}
	if w.equipTitle(e, 10) != "" || e.Def != base+3 {
		t.Fatal("wear + collection")
	}
	for _, id := range []int{-1, 2, 5, 64, 65} {
		if w.equipTitle(e, id) == "" || e.ach.Title != 10 || e.Def != base+3 {
			t.Fatal("invalid wear", id)
		}
	}
	if w.equipTitle(e, 0) != "" || e.Def != base+2 {
		t.Fatal("unequip lost collection")
	}
	e.ach.Unlocked = ^uint64(0)
	w.recompute(e, false)
	if wall := w.titleWall(e); wall.Owned != wall.Total || wall.Defense != 15 || e.Def != base+15 {
		t.Fatal("tiers must not stack", wall)
	}
}

func TestTitleWallConfig(t *testing.T) {
	var c Content
	path := filepath.Join(t.TempDir(), "titlewall.yaml")
	if err := c.loadTitleWall(path); err != nil || len(c.titleTiers) != 0 {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte("- {count: 3, defense: 2}\n- {count: 3, defense: 5}\n"), 0600); err != nil {
		t.Fatal(err)
	}
	if c.loadTitleWall(path) == nil {
		t.Fatal("duplicate tier accepted")
	}
}
