package game

import (
	"fmt"
	"mirserver/internal/net"
	"testing"
	"time"
)

func TestExcellentDropPity(t *testing.T) {
	w := &World{content: loadTestContent(t), rnd: alwaysHigh}
	hero := &Entity{Kind: "player", Level: 1}
	sword := w.content.Items[3]
	for i := 1; i < excellentEvery; i++ {
		if w.rollExcellent(sword, false, hero) != nil || hero.ach.ExcellentMisses != i {
			t.Fatalf("miss %d", i)
		}
	}
	for _, id := range []int{101, 204, 411} {
		w.rollExcellent(w.content.Items[id], false, hero)
	}
	restored := &Entity{Kind: "player"}
	w.applyPlayerData(restored, w.snapshotPlayer(hero))
	sync := w.inventorySyncOf(restored)
	if !hero.dirty || sync.ExcellentEvery != 20 || sync.ExcellentMisses != 19 {
		t.Fatal("misses not preserved across non-gear and reload")
	}
	if exc := w.rollExcellent(sword, false, restored); len(exc) == 0 || !validExc(sword, exc[0]) || restored.ach.ExcellentMisses != 0 {
		t.Fatal("guarantee failed")
	}
	w.rollExcellent(sword, false, restored)
	w.rnd = alwaysLow
	if len(w.rollExcellent(sword, true, restored)) == 0 || restored.ach.ExcellentMisses != 0 {
		t.Fatal("natural excellent must reset")
	}
}

func TestLootReachAndFullBag(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		sess := &net.Session{}
		hero := &Entity{ID: 4001, X: 32, Y: 32, Level: 1, BagCapacity: 1}
		bindPlayer(w, hero, sess)
		for _, tc := range []struct {
			d     Drop
			bonus int
		}{
			{Drop{TplID: 3}, 0}, {Drop{TplID: 3, Luck: true}, 1}, {Drop{TplID: 3, Level: 7}, 2}, {Drop{TplID: 204}, 2}, {Drop{TplID: 411}, 2}, {Drop{TplID: 3, Exc: weaponExc[:1]}, 3},
		} {
			if w.reachBonus(&tc.d) != tc.bonus {
				return fmt.Errorf("wrong reach %+v", tc)
			}
		}
		hero.Inv[0] = Item{TplID: 101, Count: 1}
		d := w.spawnDrop(32, 32, Item{TplID: 101, Count: 1}, time.Now())
		w.handlePickUp(sess, 1, d.ID, true)
		if w.drops[d.ID] == nil || hero.Inv[0].Count != 1 {
			return fmt.Errorf("full bag auto picked junk")
		}
		w.handlePickUp(sess, 2, d.ID, false)
		if hero.Inv[0].Count != 2 {
			return fmt.Errorf("manual stacking blocked")
		}
		return nil
	})
}
