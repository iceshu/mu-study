package game

import (
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestSkillPresetSaveSwapCombat(t *testing.T) {
	w, e := salvageFixture(t)
	initPlayer(e)
	e.Class = 1
	grantLearned(e, 101, 1)
	grantLearned(e, 102, 1)
	e.RuneMasks = map[int]int{101: fullSet}
	ask := func(action string, slot int, bar []int, want bool) {
		t.Helper()
		if ok, msg := w.changeSkillPreset(e, proto.SkillPresetRequest{Action: action, Slot: slot, Bar: bar}); ok != want {
			t.Fatalf("%s %d: %v %s", action, slot, ok, msg)
		}
	}
	ask("apply", 0, nil, false)
	ask("apply", 0, []int{201, 101, 0, 0}, false)
	ask("apply", 0, []int{102, 101}, false)
	ask("save", 0, nil, false)
	ask("swap", 3, nil, false)
	ask("save", 2, []int{101, 101, 0, 0}, false)
	ask("save", 2, []int{101, 201, 0, 0}, false)
	ask("save", 3, []int{102, 101, 0, 0}, true)
	e.RuneMasks = map[int]int{102: damageSocket}
	ask("swap", 3, nil, false)
	e.RuneStock = [4]int{0, 1, 1, 1}
	ask("save", 1, nil, true)
	e.LastCombatAt = time.Now()
	ask("swap", 3, nil, false)
	ask("apply", 0, []int{102, 101, 0, 0}, false)
	e.LastCombatAt = time.Now().Add(-5 * time.Second)
	players := w.players
	w.players = failingBagStore{store.NewMemory()}
	ask("swap", 3, nil, false)
	if e.RuneMasks[102] != damageSocket || e.RuneStock[1] != 1 || w.skillBar(e)[0] != 101 {
		t.Fatal("rejected swap mutated player")
	}
	w.players = players
	ask("swap", 3, nil, true)
	restored := &Entity{AccountID: 1, Class: 1, Kind: "player"}
	initPlayer(restored)
	if ok, err := w.loadPlayerInto(restored); !ok || err != nil {
		t.Fatalf("reload: %v", err)
	}
	e = restored
	if skillSyncOf(w, e).Bar != [4]int{102, 101} || e.RuneMasks[101] != fullSet || e.RuneMasks[102] != 0 || e.RuneStock != [4]int{} {
		t.Fatal("bar or rune reload")
	}
	ask("swap", 1, nil, true)
	if e.RuneMasks[102] != damageSocket || e.RuneStock != [4]int{0, 1, 1, 1} || w.skillBar(e)[0] != 101 {
		t.Fatal("round trip")
	}
	presets := e.ach.SkillPresets
	ask("apply", 0, []int{102, 101, 0, 0}, true)
	if skillSyncOf(w, e).Bar != [4]int{102, 101} || e.ach.SkillPresets != presets || e.RuneMasks[102] != damageSocket || e.RuneStock != [4]int{0, 1, 1, 1} {
		t.Fatal("order-only apply changed saved builds or runes")
	}
	ask("apply", 0, []int{101, 102, 0, 0}, true)
	if w.skillBar(e)[0] != 101 {
		t.Fatal("reset order")
	}
}
