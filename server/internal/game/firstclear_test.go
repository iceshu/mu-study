package game

import (
	"context"
	"os"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestFirstClearOnceDurable(t *testing.T) {
	db := store.NewMemory()
	w := &World{content: loadTestContent(t), players: db, rnd: alwaysLow}
	e := &Entity{Kind: "player", AccountID: 1, Level: 80}
	e.ach.CastleWon = true
	for _, id := range []int{0, 2, 3, 4, 5, 99} {
		w.claimFirst(e, id)
		if e.Gold != 0 || e.Exp != 0 || e.ach.FirstClaimed != 0 {
			t.Fatalf("invalid or failed claim mutated player: %d", id)
		}
	}
	w.players = failingBagStore{db}
	if msg := w.claimFirst(e, 1); msg != "保存失败，请重试" || e.Gold != 0 || e.Exp != 0 || e.ach.FirstClaimed != 0 {
		t.Fatal("failed save must not consume reward", msg)
	}
	w.players = db
	w.claimFirst(e, 1)
	data, err := db.LoadPlayer(context.Background(), 1)
	if err != nil || data.Gold != 5000 || data.Exp != 3000 || data.Achievements.FirstClaimed != 1 {
		t.Fatal(err, data.Gold, data.Exp, data.Achievements.FirstClaimed)
	}
	reloaded := &Entity{Kind: "player", Level: 80, AccountID: 1, ach: data.Achievements, Gold: data.Gold, Exp: data.Exp}
	if msg := w.claimFirst(reloaded, 1); msg != "已领取首通奖励" || reloaded.Gold != data.Gold || reloaded.Exp != data.Exp {
		t.Fatal(msg)
	}
}

func TestFirstClearRejectInvalidConfig(t *testing.T) {
	path := filepath.Join(t.TempDir(), "firstclear.yaml")
	const valid = "- {id: 1, kind: tower, floor: 10, gold: 100, exp: 50}\n"
	for _, fields := range []string{"id: 1, kind: party", "id: 2, kind: tower, floor: 10", "id: 2, kind: tower, floor: 101", "id: 65, kind: party", "id: 2, kind: unknown"} {
		if err := os.WriteFile(path, []byte(valid+"- {"+fields+", gold: 10, exp: 10}\n"), 0600); err != nil {
			t.Fatal(err)
		}
		if err := new(Content).loadFirstClear(path); err == nil {
			t.Fatal("accepted invalid config", fields)
		}
	}
}

func TestFirstClearMilestoneGates(t *testing.T) {
	w := &World{content: loadTestContent(t), rnd: alwaysLow}
	e := &Entity{Kind: "player", Level: 80}
	if len(w.firstRows(e)) != 8 {
		t.Fatal("missing rewards")
	}
	for _, r := range w.firstRows(e) {
		if r.Kind != "tower" {
			continue
		}
		e.tower.Best = r.Floor - 1
		before := e.Gold
		if msg := w.claimFirst(e, r.ID); msg != "尚未通关" || e.Gold != before {
			t.Fatal(r, msg)
		}
		e.tower.Best++
		w.claimFirst(e, r.ID)
		w.claimFirst(e, r.ID)
		if e.Gold != before+r.Gold || e.ach.FirstClaimed&r.bit() == 0 {
			t.Fatal(r)
		}
	}
	e.secret.Best = 1
	e.secretWeek(time.Now())
	e.ach.SquareBest, e.ach.Clears = 1, 1
	for _, r := range w.firstRows(e) {
		if r.Clear != (r.Kind != kindBloodCastle) || r.Claimed != (r.Kind == "tower") {
			t.Fatal(r)
		}
	}
}
