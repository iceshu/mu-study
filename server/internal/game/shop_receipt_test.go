package game

import (
	"fmt"
	"mirserver/internal/proto"
	"reflect"
	"testing"
)

func TestShopReceipts(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		e := &Entity{Kind: "player", X: 44, Y: 62}
		initPlayer(e)
		it := Item{TplID: 1, Count: 1, Level: 6, Luck: true, Pity: 3, Exc: []string{"atk"}}
		e.Inv[0] = it
		if !w.sellResult(e, 2, 0, 1).OK {
			return fmt.Errorf("sale rejected")
		}
		list := w.inventorySyncOf(e).Buybacks
		if len(list) != 1 || list[0].Price != e.Gold || list[0].Lvl != 6 {
			return fmt.Errorf("sync %+v", list)
		}
		key := -list[0].ID
		gold := e.Gold
		e.Gold = 0
		if w.buyResult(e, 2, key, 1).OK {
			return fmt.Errorf("free redemption")
		}
		e.Gold = gold
		for i := range bagItems(e) {
			e.Inv[i] = Item{TplID: 1, Count: 1}
		}
		if w.buyResult(e, 2, key, 1).OK || e.Gold != gold {
			return fmt.Errorf("full bag")
		}
		e.Inv[0] = Item{}
		if w.buyResult(e, 1, key, 1).OK || w.buyResult(e, 2, key, 2).OK || !w.buyResult(e, 2, key, 1).OK || !reflect.DeepEqual(e.Inv[0], it) || e.Gold != 0 || e.ach.Earned != 0 || w.buyResult(e, 2, key, 1).OK {
			return fmt.Errorf("receipt restoration/replay %+v", e.Inv[0])
		}
		res := w.recycleBatch(e, proto.RecycleReq{Quality: "sell", Slots: []int{1, 2}, Token: bagToken(e), NpcID: 2})
		if !res.OK || len(e.buybacks) != 2 {
			return fmt.Errorf("batch sale %+v", res)
		}
		stale := e.buybacks[0].id
		for i := 0; i < receiptLimit; i++ {
			e.recordSale(it, 10)
		}
		if len(e.buybacks) != receiptLimit || w.buyResult(e, 2, -stale, 1).OK {
			return fmt.Errorf("expired receipt")
		}
		e.Gold = 5000
		e.Inv = [bagSize]Item{}
		if !w.buyResult(e, 2, 101, 120).OK || !w.sellResult(e, 2, 0, 99).OK || !w.buyResult(e, 2, -e.lastReceipt, 1).OK || bagCount(e, 101) != 120 || e.Gold != 3800 {
			return fmt.Errorf("bulk stack roundtrip")
		}
		return nil
	})
}
