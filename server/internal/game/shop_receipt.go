package game

import "mirserver/internal/proto"

const receiptLimit = 12

type shopReceipt struct {
	id, price     int
	item          Item
	pressureDelta int
	market        string
}

func (e *Entity) recordSale(it Item, price int) {
	e.lastReceipt++
	keep := min(len(e.buybacks), receiptLimit-1)
	e.buybacks = append([]shopReceipt{{id: e.lastReceipt, price: price, item: it}}, e.buybacks[:keep]...)
}

func (w *World) receiptViews(e *Entity) []proto.ShopReceipt {
	if e == nil {
		return nil
	}
	var views []proto.ShopReceipt
	for _, r := range e.buybacks {
		it := r.item
		views = append(views, proto.ShopReceipt{ID: r.id, Price: r.price, InvSlot: proto.InvSlot{Slot: -1, TplID: it.TplID, Count: it.Count, Lvl: it.Level, Exc: it.Exc, Luck: it.Luck, Pity: it.Pity, Reforge: w.reforgeView(it)}})
	}
	return views
}

// Caller has checked the live shop and distance. Never accept client item data.
func (w *World) redeemSale(e *Entity, id int) proto.ShopResult {
	for i, r := range e.buybacks {
		if r.id != id {
			continue
		}
		if e.Gold < r.price {
			return shopResult(e, false, msgNotEnoughGold)
		}
		if !w.addInto(bagItems(e), r.item) {
			return shopResult(e, false, msgBagFull)
		}
		e.Gold -= r.price
		if r.market == w.mapID && r.pressureDelta != 0 {
			w.movePrice(r.item.TplID, -r.pressureDelta)
		}
		// Undo sale credit too: cycling the same item cannot farm earned gold.
		e.ach.Earned = max(0, e.ach.Earned-r.price)
		e.buybacks = append(e.buybacks[:i:i], e.buybacks[i+1:]...)
		return shopResult(e, true, msgOK)
	}
	return shopResult(e, false, "回购记录已失效")
}
