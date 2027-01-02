package game

import (
	"encoding/json"
	"mirserver/internal/proto"
	"testing"
	"time"
)

func TestFocusPersonalStreak(t *testing.T) {
	w := &World{content: loadTestContent(t), rnd: alwaysHigh}
	e := &Entity{Kind: "player", Level: 1}
	for _, b := range w.content.Monsters {
		if b.Boss && !b.Static && (b.TplID <= 0 || b.TplID >= len(e.ach.BossMisses)) {
			t.Fatalf("no pity slot: %s", b.Name)
		}
	}
	boss, other := w.content.Monsters[13], w.content.Monsters[18]
	if w.focusKill(e, boss) {
		t.Fatal("opt-in only")
	}
	if !w.setLoot(e, &proto.LootRules{Target: 30, Filter: 2, SkipPotions: true}).OK {
		t.Fatal("valid armor rejected")
	}
	if w.focusKill(e, MonsterTpl{TplID: 13}) || w.focusKill(e, MonsterTpl{TplID: 13, Boss: true, Static: true}) {
		t.Fatal("ineligible kill")
	}
	for range focusEvery - 1 {
		w.focusKill(e, boss)
	}
	w.focusKill(e, other)
	snap := w.snapshotPlayer(e)
	restored := &Entity{Kind: "player"}
	w.applyPlayerData(restored, snap)
	s := w.inventorySyncOf(restored).Loot
	if !s.SkipPotions || s.Filter != 2 || s.Target != 30 || s.Misses[13] != 4 || s.Misses[18] != 1 || bagCount(restored, 30) != 0 {
		t.Fatalf("bad sync %+v", s)
	}
	w.setLoot(restored, &proto.LootRules{Target: 31})
	w.focusKill(restored, boss)
	if bagCount(restored, 31) != 1 || restored.ach.BossMisses[13] != 0 || restored.ach.BossMisses[18] != 1 || snap.Achievements.BossMisses[13] != 4 {
		t.Fatal("retarget, snapshot or independent reset failed")
	}
	w.rnd = alwaysLow
	w.focusKill(restored, other)
	if bagCount(restored, 31) != 2 || restored.ach.BossMisses[18] != 0 {
		t.Fatal("early hit must reset")
	}
}

func TestFocusBagAndFilters(t *testing.T) {
	w := &World{content: loadTestContent(t), rnd: alwaysLow}
	e := &Entity{Kind: "player", BagCapacity: 1}
	var req proto.GearScoreReq
	if err := json.Unmarshal([]byte(`{"action":"loot","loot":{"target":30,"filter":2,"skipPotions":true,"misses":{"13":4}}}`), &req); err != nil || !w.setLoot(e, req.Loot).OK || e.ach.BossMisses[13] != 0 {
		t.Fatal("invalid client authority")
	}
	for _, q := range []*proto.LootRules{nil, {Target: -1}, {Target: 99999}, {Target: 411}, {Target: 5}, {Target: 101}, {Filter: 3}, {Filter: -1}} {
		if w.setLoot(e, q).OK || e.ach.LootTarget != 30 {
			t.Fatal("invalid rule accepted", q)
		}
	}
	e.Inv[0] = Item{TplID: 101, Count: 1}
	boss := w.content.Monsters[13]
	w.focusKill(e, boss)
	if e.ach.BossMisses[13] != 4 || e.Inv[0].TplID != 101 {
		t.Fatal("bag full lost guarantee")
	}
	e.Inv[0] = Item{}
	w.rnd = alwaysHigh
	w.focusKill(e, boss)
	if e.Inv[0].TplID != 30 || e.ach.BossMisses[13] != 0 {
		t.Fatal("guarantee not delivered")
	}
	for _, d := range []Drop{{}, {TplID: 31}, {TplID: 204}, {TplID: 411}, {TplID: 3, Level: 7}, {TplID: 3, Exc: weaponExc[:1]}} {
		if !w.lootAllowed(e, &d) {
			t.Fatal("protected drop skipped", d)
		}
	}
	for _, d := range []Drop{{TplID: 101}, {TplID: 3}, {TplID: 3, Luck: true}, {TplID: 3, Level: 6}} {
		if w.lootAllowed(e, &d) {
			t.Fatal("filter bypassed", d)
		}
	}
	w.setLoot(e, &proto.LootRules{Filter: 1})
	if w.lootAllowed(e, &Drop{TplID: 31}) || !w.lootAllowed(e, &Drop{TplID: 3, Luck: true}) || !w.lootAllowed(e, &Drop{TplID: 101}) {
		t.Fatal("white gear filter")
	}
}

func TestFocusDropLoop(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		w.rnd = alwaysHigh
		e := &Entity{Kind: "player"}
		w.setLoot(e, &proto.LootRules{Target: 30})
		w.rollDrops(&Entity{TplID: 13, X: 32, Y: 32}, e, time.Now())
		if e.ach.BossMisses[13] != 1 {
			t.Errorf("want one roll per kill")
		}
		return nil
	})
}
