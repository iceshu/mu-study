package game

import (
	"sync/atomic"
	"testing"
)

func advanceFixture(t *testing.T) (*World, *Entity) {
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	w.rnd = alwaysHigh
	e := &Entity{ID: 1, Kind: "player", Class: 1, Level: 1, Gold: 1000000}
	e.mounts.Owned = 1
	e.mounts.Equipped = 1
	w.entities[1] = e
	w.recompute(e, true)
	w.ride(e, 1)
	return w, e
}
func TestAdvanceCostsPityAndStats(t *testing.T) {
	w, e := advanceFixture(t)
	def := e.Def
	act := func(id, fee int) { w.mountAction(e, "advance", id, fee) }
	act(1, 2000)
	e.Inv[0] = Item{TplID: 201, Count: 99}
	act(2, 2000)
	act(1, 0)
	if e.Gold != 1000000 || e.Inv[0].Count != 99 || e.mounts.Failures[0] != 0 {
		t.Fatal("invalid request charged")
	}
	for i := 1; i < 5; i++ {
		act(1, 2000)
		if e.mounts.Failures[0] != i || e.Def != def || e.mountStar(1) != 0 {
			t.Fatal("bad failure")
		}
	}
	var restored Entity
	w.applyPlayerData(&restored, w.snapshotPlayer(e))
	if restored.mounts != e.mounts {
		t.Fatal("lost pity")
	}
	act(1, 2000)
	if e.Def != def+1 || e.Speed != 8.88 || e.mounts.Failures[0] != 0 || e.Gold != 990000 || e.Inv[0].Count != 94 || w.snapshots([]int64{1})[0].MountStar != 1 {
		t.Fatal("bad guarantee", e.Def, e.Speed, e.mounts)
	}
	w.rnd = alwaysLow
	for i := 2; i <= 10; i++ {
		act(1, i*2000)
	}
	act(1, 22000)
	if e.mounts.Stars[0] != 10 || e.Gold != 882000 || e.Inv[0].Count != 40 || e.Def != def+10 || e.Speed != 9.6 {
		t.Fatal("cap or costs")
	}
}
func TestWingAdvance(t *testing.T) {
	for _, guarantee := range []bool{true, false} {
		w, e := advanceFixture(t)
		e.Inv[0] = Item{TplID: 403, Count: 1, Level: 1, Luck: true}
		e.Inv[1] = Item{TplID: 207, Count: 20}
		act := func() { w.mountAction(e, "wings", 0, 80000) }
		if guarantee {
			for i := 1; i <= 3; i++ {
				act()
				if e.Inv[0].TplID != 403 || e.Inv[1].Count != 20-i*5 || e.mounts.WingFailures != i || e.Gold != 1000000-i*80000 {
					t.Fatal("wrong failure costs")
				}
			}
		} else {
			w.rnd = alwaysLow
		}
		act()
		if e.Inv[0].TplID != 413 || !e.Inv[0].Luck || e.mounts.WingFailures != 0 {
			t.Fatal("synthesis")
		}
		e.Equip = map[string]Item{"wings": e.Inv[0]}
		w.recompute(e, false)
		if e.Gear.WingTier != 2 || e.Gear.DmgUp != 27 || e.Gear.Absorb != 27 {
			t.Fatal(e.Gear)
		}
	}
}
