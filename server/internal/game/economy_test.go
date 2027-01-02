package game

import (
	"context"
	"fmt"
	"math"
	"reflect"
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestEconomyShop(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		a := &Entity{Kind: "player", X: 44, Y: 62, Gold: 500000}
		b := *a
		if got := w.buyResult(a, 2, 201, 1, 50000); !got.OK || got.Unit != 50000 || a.Gold != 450000 {
			return fmt.Errorf("buy %+v", got)
		}
		found := false
		for _, q := range w.talkResult(&b, 2).Quotes {
			if q.TplID == 201 && q.Base == 50000 && q.Buy == 52500 && q.Sell == 26250 {
				found = true
			}
		}
		if !found {
			return fmt.Errorf("missing fresh quotes")
		}
		for _, unit := range []int{-1, 1, 50000} {
			if w.buyResult(&b, 2, 201, 1, unit).OK || b.Gold != 500000 || w.pressure[201] != 1 {
				return fmt.Errorf("stale or injected unit")
			}
		}
		if w.sellResult(a, 2, 0, 1, 1).OK || !w.sellResult(a, 2, 0, 1, 26250).OK || a.Gold != 476250 || w.pressure[201] != 0 {
			return fmt.Errorf("sell")
		}
		if !w.buyResult(a, 2, -a.lastReceipt, 1).OK || w.pressure[201] != 1 || a.Gold != 450000 {
			return fmt.Errorf("buyback")
		}
		if !w.buyResult(&b, 2, 201, 8).OK || b.Gold != 80000 || w.shopQuote(201, 50000).Buy != 60000 {
			return fmt.Errorf("cap or legacy buy")
		}
		b.Gold = math.MaxInt
		if w.sellResult(&b, 2, 0, 8).OK || b.Inv[0].Count != 8 || w.pressure[201] != 4 {
			return fmt.Errorf("overflow sale")
		}
		b.Gold = 0
		if !w.sellResult(&b, 2, 0, 8).OK || b.Gold != 240000 || w.shopQuote(201, 50000).Buy != 40000 {
			return fmt.Errorf("floor")
		}
		if adjustedPrice(math.MaxInt, 25) != 0 || w.buyResult(a, 2, 201, math.MaxInt).OK {
			return fmt.Errorf("overflow buy")
		}
		return nil
	})
}

func TestEconomyConversion(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		e := &Entity{Kind: "player", ID: 32, AccountID: 1, X: 57, Y: 58, BagCapacity: 2}
		e.Inv[0] = Item{TplID: 201, Count: 5}
		e.Inv[1] = Item{TplID: 101, Count: 1}
		if d := w.talkResult(e, 5); !d.OK || d.Kind != "chaos" || len(d.Conversions) != 3 {
			return fmt.Errorf("dialog %+v", d)
		}
		q := proto.ConvertMaterialReq{NpcID: 5, ID: 1, Count: 2}
		reject := func(req proto.ConvertMaterialReq) bool {
			before := *e
			got := w.convertMaterial(e, req)
			return !got.OK && got.Msg != "" && reflect.DeepEqual(*e, before)
		}
		for _, n := range []int{-1, 0, 2, 3, 100, math.MaxInt} {
			bad := q
			bad.Count = n
			if !reject(bad) {
				return fmt.Errorf("space/count/stock: %d", n)
			}
		}
		e.Inv[0].Count = 3
		e.Inv[1] = Item{TplID: 201, Count: 1}
		bad := q
		bad.ID = 999
		if !reject(bad) {
			return fmt.Errorf("recipe")
		}
		bad = q
		bad.NpcID = 2
		if !reject(bad) {
			return fmt.Errorf("npc")
		}
		e.X = 0
		if !reject(q) {
			return fmt.Errorf("range")
		}
		e.X = 57
		e.Dead = true
		if !reject(q) {
			return fmt.Errorf("dead")
		}
		e.Dead = false
		w.players = failingBagStore{store.NewMemory()}
		if !reject(q) {
			return fmt.Errorf("save rollback")
		}
		w.players = store.NewMemory()
		got := w.convertMaterial(e, q)
		if !got.OK || got.Output != 202 || got.Count != 2 || bagCount(e, 201) != 0 || bagCount(e, 202) != 2 || !reject(q) {
			return fmt.Errorf("conversion %+v", got)
		}
		data, err := w.players.LoadPlayer(context.Background(), e.AccountID)
		if err != nil || len(data.Inventory) != 1 || data.Inventory[0].TplID != 202 || data.Inventory[0].Count != 2 {
			return fmt.Errorf("persisted bag %v: %v", data.Inventory, err)
		}
		return nil
	})
}

func TestCraftReserveCritical(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		for _, id := range []int{1, 2} {
			e := &Entity{Kind: "player", BagCapacity: 1}
			e.ach.Mining.Stock[0] = 5
			e.ach.Fishing.Stock[0] = 1
			e.ach.Garden.Herbs = 3
			if id == 2 {
				e.Inv[0] = Item{TplID: 101, Count: stackMax - 4}
			}
			before := *e
			if q, _ := w.craft(e, id, time.Now()); q != "" || !reflect.DeepEqual(before, *e) {
				return fmt.Errorf("charged without critical space %d", id)
			}
			e.BagCapacity = 2
			if q, msg := w.craft(e, id, time.Now()); q != "critical" || e.Inv[1].Count == 0 {
				return fmt.Errorf("configured crit %d %s %s", id, q, msg)
			}
		}
		return nil
	})
}
