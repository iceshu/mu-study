package game

import (
	"context"
	"math"
	"testing"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestRecycleHandler(t *testing.T) {
	w := newLorenciaWorld(t)
	db := newCountingPlayers()
	w.UseStore(db)
	sess := &net.Session{}
	callWorld(t, w, func(w *World) error {
		e := &Entity{ID: w.allocID(), AccountID: 42, X: 50, Y: 55, SpawnIdx: -1}
		initPlayer(e)
		e.Inv[0] = Item{TplID: 1, Count: 1}
		e.Inv[1] = Item{TplID: 2, Count: 1, Level: 7}
		e.Equip["weapon"] = e.Inv[0]
		bindPlayer(w, e, sess)
		return nil
	})
	w.onRecycle(sess, proto.Frame{Seq: 1, Payload: []byte(`{"quality":"white"}`)})
	callWorld(t, w, func(*World) error { return nil }) // drain the posted command
	saved, err := db.LoadPlayer(context.Background(), 42)
	if err != nil || db.saves() != 1 || saved.Gold != 40 || saved.Exp != 1 || len(saved.Equipment) != 1 || len(saved.Inventory) != 1 || saved.Inventory[0].Slot != 1 {
		t.Fatalf("handler snapshot: %+v %v", saved, err)
	}
}

func TestRecycleFilterAndRewards(t *testing.T) {
	w := &World{players: store.NewMemory(), content: &Content{Items: map[int]ItemTpl{
		1: {Type: "equip", Price: 2001}, 2: {Type: "jewel", Price: 50000},
		3: {Type: "hp", Price: 20}, 4: {Type: "equip", Price: 80000},
	}}}
	piece := Item{TplID: 1, Count: 1}
	e := &Entity{Kind: "player", AccountID: 1, Level: 20, Gold: 12, Equip: map[string]Item{"weapon": piece}, BagCapacity: 48}
	e.Inv[0], e.Inv[47], e.Inv[48] = piece, piece, piece
	e.Inv[47].Level = 6
	e.Inv[1] = Item{TplID: 1, Count: 1, Level: 7}
	e.Inv[2] = Item{TplID: 1, Count: 1, Exc: []string{"atk"}}
	e.Inv[3] = Item{TplID: 2, Count: 1}
	e.Inv[4] = Item{TplID: 3, Count: 1}
	e.Inv[5] = Item{TplID: 99, Count: 1}
	e.Inv[6] = Item{TplID: 1, Count: 2}
	e.Inv[7] = Item{TplID: 4, Count: 1, Level: 9}
	e.Inv[8] = Item{TplID: 1, Count: 1, Level: maxEnhance + 1}
	if r := w.tryRecycle(e, "white"); !r.OK || r.Count != 2 || r.Gold != 2000 || r.Exp != 10 || e.Gold != 2012 || e.Exp != 10 || !slotEmpty(e.Inv[0]) || !slotEmpty(e.Inv[47]) {
		t.Fatalf("white: %+v", r)
	}
	if r := w.tryRecycle(e, "white_blue"); !r.OK || r.Count != 2 || r.Gold != 41000 || r.Exp != 34 || !slotEmpty(e.Inv[1]) || !slotEmpty(e.Inv[7]) {
		t.Fatalf("blue: %+v", r)
	}
	for _, i := range []int{2, 3, 4, 5, 6, 8, 48} {
		if slotEmpty(e.Inv[i]) {
			t.Fatalf("lost protected slot %d", i)
		}
	}
	saved, err := w.players.LoadPlayer(context.Background(), 1)
	if err != nil || saved.Gold != 43012 || saved.Exp != 44 || len(saved.Equipment) != 1 || e.Equip["weapon"].TplID != 1 || w.tryRecycle(e, "white_blue").OK {
		t.Fatalf("unexpected state: %+v %v", saved, err)
	}
}

func TestRecycleAtomic(t *testing.T) {
	w := &World{content: &Content{Items: map[int]ItemTpl{1: {Type: "equip", Price: 100}}}}
	e := &Entity{Kind: "player", AccountID: 1, Level: 1, Exp: w.expToNext(1) - 1}
	applyClassBase(w.content, e)
	e.Inv[0] = Item{TplID: 1, Count: 1}
	reject := func(filter string) {
		t.Helper()
		gold, exp := e.Gold, e.Exp
		if w.tryRecycle(e, filter).OK || slotEmpty(e.Inv[0]) || e.Gold != gold || e.Exp != exp || e.Level != 1 || e.FreePoints != 0 {
			t.Fatal("failed recycle mutated player")
		}
	}
	reject("all")
	w.trades = map[int64]*trade{e.ID: {}}
	reject("white")
	w.trades = nil
	e.Gold = math.MaxInt
	reject("white")
	e.Gold = 0
	w.players = failingBagStore{store.NewMemory()}
	reject("white")
	w.players = store.NewMemory()
	if !w.tryRecycle(e, "white").OK || e.Level != 2 || e.Exp != 0 || e.FreePoints != freePointsPerLevel {
		t.Fatal("level-up not committed")
	}
}
