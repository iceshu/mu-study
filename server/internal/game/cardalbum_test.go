package game

import (
	"encoding/json"
	"os"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestCardAlbumDropCollectFuse(t *testing.T) {
	w := codexWorld(t)
	a := &w.content.Codex.album
	a.Chance = 100
	e := &Entity{Class: 1, Level: 1, AccountID: 9}
	w.recompute(e, true)
	hp, def := e.MaxHP, e.Def
	w.dropCard(e, 99999)
	if len(e.codex.Cards) != 0 {
		t.Fatal("unknown drop")
	}
	reject := func(id, target int) {
		t.Helper()
		if ok, _ := w.bindCard(e, id, target); ok {
			t.Fatalf("accepted %d -> %d", id, target)
		}
	}
	reject(1, 1)
	e.ID, e.Kind = 1, "player"
	mob := &Entity{ID: 2, Kind: "monster", TplID: 1}
	w.killMonster(mob, e, time.Now())
	w.killMonster(mob, e, time.Now()) // repeated death must not grant a second card
	if !e.dirty || e.codex.Cards[1].Copies != 1 || w.albumBonus(e).HP != 0 {
		t.Fatal("unbound drop")
	}
	reject(1, 2)
	e.Dead = true
	reject(1, 1)
	e.Dead = false
	reject(99999, 1)
	for i, cost := range a.Costs {
		if i > 0 {
			reject(1, i+1)
			for range cost {
				w.dropCard(e, 1)
			}
		}
		old := e.codex
		if ok, msg := w.bindCard(e, 1, i+1); !ok {
			t.Fatal(msg)
		}
		reject(1, i+1)
		if old.Cards[1].Copies != cost || e.codex.Cards[1] != (store.MonsterCard{Stars: i + 1}) || e.MaxHP != hp+(i+1)*a.HP || e.HP != hp || e.Def != def {
			t.Fatal("cost, snapshot or stats", i, e.codex.Cards)
		}
	}
	w.dropCard(e, 1)
	reject(1, 4)
	if e.codex.Cards[1].Copies != 0 {
		t.Fatal("maxed drop")
	}
}

func TestCardAlbumSets(t *testing.T) {
	w := codexWorld(t)
	a := &w.content.Codex.album
	a.Chance = 100
	e := &Entity{Class: 1, Level: 1, AccountID: 9}
	w.recompute(e, true)
	def := e.Def
	for _, s := range a.Sets {
		for j, id := range s.IDs {
			w.dropCard(e, id)
			if ok, msg := w.bindCard(e, id, 1); !ok {
				t.Fatal(msg)
			}
			if j == 2 {
				def += s.Defense
			}
			if e.Def != def {
				t.Fatal("set defense", s, j, e.Def, def)
			}
		}
	}
	data, err := json.Marshal(e.codex)
	if err != nil {
		t.Fatal(err)
	}
	var saved store.Codex
	if err = json.Unmarshal(data, &saved); err != nil {
		t.Fatal(err)
	}
	if w.albumBonus(&Entity{codex: saved}) != w.albumBonus(e) {
		t.Fatal("lost bonuses")
	}
}

func TestCardAlbumFixture(t *testing.T) {
	path := os.Getenv("ALBUM_FIXTURE")
	if path == "" {
		t.Skip("optional Godot fixture")
	}
	w := codexWorld(t)
	e := &Entity{Class: 1, Level: 1}
	e.codex.Cards = map[int]store.MonsterCard{1: {Stars: 2, Copies: 4}, 2: {Stars: 3}, 3: {Stars: 1, Copies: 1}, 9: {Copies: 1}, 11: {Stars: 1}}
	data, err := json.Marshal(w.codexState(e))
	if err != nil {
		t.Fatal(err)
	}
	if err = os.WriteFile(path, data, 0644); err != nil {
		t.Fatal(err)
	}
}
