package game

import (
	"reflect"
	"testing"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func salvageFixture(t *testing.T) (*World, *Entity) {
	t.Helper()
	c, err := LoadContent("../../configs")
	if err != nil {
		t.Fatal(err)
	}
	return &World{content: c, players: store.NewMemory()}, &Entity{Kind: "player", AccountID: 1, BagCapacity: 48}
}
func TestSalvageYieldAndProtection(t *testing.T) {
	w, e := salvageFixture(t)
	piece := Item{TplID: 1, Count: 1}
	e.Equip = map[string]Item{"weapon": piece}
	e.Inv[0], e.Inv[1], e.Inv[47], e.Inv[48] = piece, piece, piece, piece
	e.Inv[1].Level = 6
	e.Inv[47].Level = 7
	for i := 2; i <= 10; i++ {
		e.Inv[i] = piece
	}
	e.Inv[2].Luck = true
	e.Inv[3].Level = 10
	e.Inv[4].Exc = []string{"atk"}
	e.Inv[5].Exc = []string{"gem:1"}
	e.Inv[6].Pity = 1
	e.Inv[7].Reforge = &store.ReforgeState{}
	e.Inv[8].TplID = 401
	e.Inv[9].Count = 2
	e.Inv[10].Exc = []string{"element:ice"}
	v := w.trySalvage(e, proto.SalvageReq{Action: "view"})
	if !v.OK || len(v.Pieces) != 3 || v.Protected != 9 || v.Pieces[0].Yield != 2 || v.Pieces[1].Yield != 8 || v.Pieces[2].Yield != 15 {
		t.Fatalf("view: %+v", v)
	}
	before := e.Inv
	q := proto.SalvageReq{Action: "break", Token: v.Token}
	for _, i := range []int{-1, 0, 2, 3, 4, 5, 6, 7, 8, 9, 10, 47, 48, 80} {
		q.Slots = []int{0, i}
		if w.trySalvage(e, q).OK || !reflect.DeepEqual(before, e.Inv) {
			t.Fatalf("accepted %d", i)
		}
	}
	q.Slots = []int{0, 1, 47}
	q.Blue = true
	w.trades = map[int64]*trade{e.ID: {}}
	if w.trySalvage(e, q).OK {
		t.Fatal("trade")
	}
	w.trades = nil
	e.Dead = true
	if w.trySalvage(e, q).OK {
		t.Fatal("dead")
	}
	e.Dead = false
	e.Inv[1].Level++
	if w.trySalvage(e, q).OK {
		t.Fatal("stale")
	}
	e.Inv[1].Level--
	w.players = failingBagStore{store.NewMemory()}
	if w.trySalvage(e, q).OK || !reflect.DeepEqual(before, e.Inv) || e.codex.Items[essenceID] {
		t.Fatal("save rollback")
	}
	w.players = store.NewMemory()
	if r := w.trySalvage(e, q); !r.OK || r.Balance != 25 || len(r.Pieces) != 0 || e.Inv[48].Count != 1 || e.Equip["weapon"].Count != 1 || w.trySalvage(e, q).OK {
		t.Fatalf("batch: %+v", r)
	}
}
func TestSalvageShopAtomic(t *testing.T) {
	w, e := salvageFixture(t)
	for _, o := range w.content.Salvage.Shop {
		e.Inv = [bagSize]Item{}
		if !w.addItem(e, Item{TplID: essenceID, Count: o.Cost - 1}) {
			t.Fatal("seed")
		}
		q := proto.SalvageReq{Action: "buy", Tpl: o.Tpl, Token: w.salvageView(e).Token}
		if w.trySalvage(e, q).OK {
			t.Fatal("underpaid")
		}
		w.addItem(e, Item{TplID: essenceID, Count: 1})
		q.Token = w.salvageView(e).Token
		before := e.Inv
		w.players = failingBagStore{store.NewMemory()}
		if w.trySalvage(e, q).OK || !reflect.DeepEqual(before, e.Inv) {
			t.Fatal("save rollback")
		}
		w.players = store.NewMemory()
		if r := w.trySalvage(e, q); !r.OK || r.Balance != 0 || e.Inv[0].TplID != o.Tpl || e.Inv[0].Count != 1 {
			t.Fatalf("exchange: %+v", r)
		}
	}
	e.BagCapacity = 1
	e.Inv[0] = Item{TplID: essenceID, Count: 99}
	w.content.Salvage.Shop[0].Cost = 50
	q := proto.SalvageReq{Action: "buy", Tpl: 201, Token: w.salvageView(e).Token}
	if w.trySalvage(e, q).OK || e.Inv[0].Count != 99 {
		t.Fatal("full bag lost essence")
	}
	q.Tpl = 1
	if w.trySalvage(e, q).OK {
		t.Fatal("unlisted")
	}
}
