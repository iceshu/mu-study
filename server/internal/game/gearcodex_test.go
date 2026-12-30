package game

import (
	"encoding/json"
	"os"
	"testing"

	"mirserver/internal/store"
)

func TestGearCodexFeed(t *testing.T) {
	w := codexWorld(t)
	e := &Entity{Class: 1, Level: 1, AccountID: 9}
	w.recompute(e, true)
	hp, def := e.MaxHP, e.Def
	axe := Item{TplID: 1, Count: 1}
	e.Inv[0] = axe
	if ok, _ := w.feedGear(e, 1, 1); ok {
		t.Fatal("ate last copy")
	}
	for i := 1; i <= 7; i++ {
		e.Inv[i] = axe
	}
	if ok, _ := w.feedGear(e, 101, 1); ok {
		t.Fatal("potion accepted")
	}
	if ok, _ := w.feedGear(e, 1, 2); ok {
		t.Fatal("skipped tier")
	}
	for i, tier := range w.content.Codex.gear.Tiers {
		before := len(spareGear(e, 1))
		if ok, msg := w.feedGear(e, 1, i+1); !ok {
			t.Fatal(msg)
		}
		if ok, _ := w.feedGear(e, 1, i+1); ok {
			t.Fatal("replay")
		}
		if len(spareGear(e, 1)) != before-tier.Cost || e.Inv[0].TplID != 1 || e.HP != hp || e.MaxHP != hp+tier.HP || e.Def != def+tier.Def {
			t.Fatal("cost or cumulative stats", i, e.MaxHP, e.Def)
		}
	}
	if ok, _ := w.feedGear(e, 1, 4); ok || e.codex.Stars[1] != 3 || len(spareGear(e, 1)) != 1 {
		t.Fatal("cap")
	}
	loaded := &Entity{}
	w.applyPlayerData(loaded, w.snapshotPlayer(e))
	w.recompute(loaded, false)
	if loaded.MaxHP != hp+5 || loaded.Def != def+1 || loaded.codex.Stars[1] != 3 {
		t.Fatal("lost stats on reload")
	}
}

func TestGearCodexProtection(t *testing.T) {
	w := codexWorld(t)
	e := &Entity{AccountID: 7, Equip: map[string]Item{"weapon": {TplID: 1, Count: 1}}}
	for i := 0; i < 4; i++ {
		e.Inv[i] = Item{TplID: 1, Count: 1}
	}
	e.Inv[0].Luck = true
	e.Inv[1].Level = 1
	e.Inv[2].Exc = []string{"socket:1"}
	e.Inv[3].Reforge = &store.ReforgeState{}
	if ok, _ := w.feedGear(e, 1, 1); ok {
		t.Fatal("consumed protected gear")
	}
	e.Inv[4] = Item{TplID: 1, Count: 1}
	e.codex.Stars = map[int]int{2: 1}
	w.players = failingBagStore{store.NewMemory()}
	if ok, _ := w.feedGear(e, 1, 1); ok || e.Inv[4].TplID != 1 || e.codex.Stars[1] != 0 {
		t.Fatal("save failure leaked")
	}
	w.players = nil
	if ok, msg := w.feedGear(e, 1, 1); !ok || e.Inv[4].TplID != 0 || e.Equip["weapon"].TplID != 1 || w.starBonus(e).HP != 2 {
		t.Fatal(msg)
	}
}

func TestGearCodexFixture(t *testing.T) {
	w := codexWorld(t)
	e := &Entity{Class: 1, Level: 1}
	for id, n := range []int{4, 2, 7, 1, 3, 1, 2, 1} {
		for range n {
			if !w.addItem(e, Item{TplID: id + 1, Count: 1}) {
				t.Fatal("bag")
			}
		}
	}
	for _, id := range []int{1, 3, 3, 3, 5} {
		if ok, msg := w.feedGear(e, id, e.codex.Stars[id]+1); !ok {
			t.Fatal(msg)
		}
	}
	data, err := json.Marshal(w.codexState(e))
	if err != nil {
		t.Fatal(err)
	}
	if path := os.Getenv("GEARCODEX_FIXTURE"); path != "" {
		if err := os.WriteFile(path, data, 0600); err != nil {
			t.Fatal(err)
		}
	}
}
