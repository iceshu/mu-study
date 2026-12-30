package game

import (
	"context"
	"fmt"
	"math"
	"os"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestWantedListAndBounty(t *testing.T) {
	w := &World{content: loadTestContent(t), entities: map[int64]*Entity{}}
	if w.content.Wanted != (wantedConfig{1000, 100000}) {
		t.Fatal(w.content.Wanted)
	}
	for id := int64(1); id <= 6; id++ {
		w.entities[id] = &Entity{Kind: "player", ID: id, AccountID: id, PKCount: int(id)}
	}
	p, target := w.entities[1], w.entities[2]
	w.entities[6].Dead = true
	p.Gold = 2000
	q := wantedRequest{Action: "fund", Target: 2, Step: 1000}
	for _, bad := range []wantedRequest{{Action: "claim", Target: 2}, {Action: "fund", Target: 6, Step: 1000}, {Action: "fund", Target: 2, Step: -1}, {Action: "fund", Target: 1, Step: 1000}} {
		if w.wanted(p, bad)["msg"] == "" || p.Gold != 2000 {
			t.Fatal(bad)
		}
	}
	out := w.wanted(p, q)
	rows := out["rows"].([]map[string]any)
	if out["total"] != 4 || len(rows) != 3 || rows[0]["id"] != target.ID || rows[1]["pk"] != 5 || p.Gold != 1000 || target.wantedGold != 1000 {
		t.Fatal(out)
	}
	w.wanted(p, q) // stale revision
	q.Rev++
	w.wanted(target, q) // self
	w.content.Wanted.Cap = 1000
	w.wanted(p, q)
	if p.Gold != 1000 || target.wantedRev != 1 || target.wantedGold != 1000 {
		t.Fatal("replay, self or cap")
	}
	target.PKCount = 1
	if w.wanted(p, wantedRequest{Action: "info", Page: math.MaxInt})["total"] != 3 || target.wantedGold != 1000 {
		t.Fatal("decay")
	}
	target.PKCount = 2
	w.content.Wanted.Cap = 2000
	p.Gold = 999
	w.wanted(p, q)
	if target.wantedRev != 1 {
		t.Fatal("unpaid")
	}
	w.instance = true
	w.notePlayerKill(p, target, time.Now())
	if target.wantedGold != 1000 {
		t.Fatal("event payout")
	}
	w.instance = false
	p.Gold = math.MaxInt
	w.notePlayerKill(p, target, time.Now())
	if p.Gold != math.MaxInt || target.wantedGold != 1000 {
		t.Fatal("overflow")
	}
}

func TestWantedClaimOnKill(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		sponsor := socialPlayer(w, "sponsor", 1, classWarrior, 10, 30, 30)
		target := socialPlayer(w, "target", 2, classWarrior, 10, 31, 30)
		hunter := socialPlayer(w, "hunter", 3, classWarrior, 10, 32, 30)
		target.PKCount = pkMurderer
		sponsor.Gold = 1000
		hunter.Gold = 10
		w.players = store.NewMemory()
		w.wanted(sponsor, wantedRequest{Action: "fund", Target: target.ID, Step: 1000})
		w.killPlayer(target, hunter, time.Now())
		w.notePlayerKill(hunter, target, time.Now())
		if target.wantedGold != 0 || target.wantedRev != 2 || sponsor.Gold != 0 || hunter.Gold != 1010 || hunter.PKCount != 0 {
			return fmt.Errorf("settlement pool=%d hunter=%d", target.wantedGold, hunter.Gold)
		}
		return nil
	})
}

func TestWantedSQLiteRollback(t *testing.T) {
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, filepath.Join(t.TempDir(), "wanted.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	w := &World{content: loadTestContent(t), players: db, entities: map[int64]*Entity{}}
	for _, name := range []string{"payer", "outlaw"} {
		acc, err := db.Create(ctx, name, "test", 1)
		if err != nil {
			t.Fatal(err)
		}
		w.entities[acc.ID] = &Entity{ID: acc.ID, AccountID: acc.ID, Kind: "player", Name: name, Level: 10, Class: 1}
	}
	p, target := w.entities[1], w.entities[2]
	p.Gold, target.PKCount = 2100, 2
	q := wantedRequest{Action: "fund", Target: target.ID, Step: 1000}
	w.wanted(p, q)
	a, err := db.LoadPlayer(ctx, p.AccountID)
	if err != nil || a.Gold != 1100 {
		t.Fatal(err, a.Gold)
	}
	b, err := db.LoadPlayer(ctx, target.AccountID)
	if err != nil || b.WantedGold != 1000 || b.WantedRev != 1 {
		t.Fatal(err, b.WantedGold)
	}
	db.Close()
	q.Rev = 1
	w.wanted(p, q)
	w.notePlayerKill(p, target, time.Now())
	if p.Gold != 1100 || target.wantedGold != 1000 || target.wantedRev != 1 {
		t.Fatal("failed transaction leaked")
	}
}

func TestWantedConfig(t *testing.T) {
	path := filepath.Join(t.TempDir(), "wanted.yaml")
	c := Content{}
	if err := c.loadWanted(path); err != nil || c.Wanted.Step != 0 {
		t.Fatal(err)
	}
	for _, cfg := range []string{"step: 0\ncap: 100", "step: 10\ncap: 15", "step: 1\ncap: 100000001"} {
		if err := os.WriteFile(path, []byte(cfg), 0600); err != nil {
			t.Fatal(err)
		}
		if c.loadWanted(path) == nil {
			t.Fatal(cfg)
		}
	}
}
