package game

import (
	"context"
	"maps"
	"reflect"
	"testing"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestPresetSaveSwap(t *testing.T) {
	db := store.NewMemory()
	w := &World{content: loadTestContent(t), players: db}
	e := &Entity{AccountID: 17, Class: 1, Agi: 30, Str: 40, Level: 20}
	run := func(action string, slot int, name string, want bool) {
		t.Helper()
		before := *e
		before.Equip = maps.Clone(e.Equip)
		ok, msg := w.changePreset(e, proto.PresetRequest{Action: action, Slot: slot, Name: name})
		if ok != want || !ok && !reflect.DeepEqual(before, *e) {
			t.Fatalf("%s %d: ok=%v msg=%s or non-atomic failure", action, slot, ok, msg)
		}
	}
	run("save", 0, "", false)
	run("save", 4, "", false)
	run("save", 1, "", false)
	run("swap", 2, "", false)
	sword := Item{TplID: 3, Count: 1, Level: 2, Luck: true}
	e.Equip = map[string]Item{"weapon": sword}
	for i := 1; i <= 3; i++ {
		run("save", i, "", true)
	}
	for _, name := range []string{"  ", "超长的名字超过八个字", "战\n士"} {
		run("rename", 3, name, false)
	}
	run("rename", 3, " 讨伐 ", true)
	run("save", 3, "", true)
	data, err := db.LoadPlayer(context.Background(), 17)
	if err != nil || data.Achievements.Presets[2].Name != "讨伐" {
		t.Fatalf("persistence: %v", err)
	}
	w.applyPlayerData(e, data)
	e.Equip["weapon"] = Item{TplID: 1, Count: 1}
	e.Equip["helmet"] = Item{TplID: 18, Count: 1}
	run("save", 2, "", true)
	e.Inv[0] = Item{TplID: 3, Count: 1, Level: 2} // not lucky: not a match
	run("swap", 3, "", false)
	e.Inv[1] = sword
	e.Dead = true
	run("swap", 3, "", false)
	e.Dead = false
	e.Class = 2
	run("swap", 3, "", false)
	e.Class = 1
	e.Agi = 1
	run("swap", 3, "", false)
	e.Agi = 30
	for j := 2; j < bagCapacity(e); j++ {
		e.Inv[j] = Item{TplID: 101, Count: 1}
	}
	run("swap", 3, "", false)
	e.Inv[2] = Item{}
	w.players = failingBagStore{db}
	run("swap", 3, "", false)
	w.players = db
	run("swap", 3, "", true)
	if len(e.Equip) != 1 || !reflect.DeepEqual(e.Equip["weapon"], sword) || e.Inv[0].Luck || e.Inv[1].TplID != 1 || e.Inv[2].TplID != 18 {
		t.Fatal("wrong gear after exchange")
	}
	run("swap", 2, "", true)
	if e.Equip["helmet"].TplID != 18 || !e.Inv[1].Luck || !slotEmpty(e.Inv[2]) {
		t.Fatal("round trip lost gear")
	}
	delete(e.Equip, "weapon")
	e.Inv[1] = Item{}
	run("swap", 2, "", false)
}
