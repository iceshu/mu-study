package game

import (
	"encoding/json"
	"slices"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

const (
	// tradeRange is how close (Chebyshev tiles) both sides must stand.
	tradeRange   = 3
	tradeAskTTL  = 20 * time.Second
	tradeMaxItem = 12

	msgTrading       = "trading"
	msgTradeAsked    = "asked"
	msgNoTradeAsk    = "no request"
	msgTradeDeclined = "declined"
	msgTradeCanceled = "cancelled"
	msgTradeChanged  = "offer changed"
	msgTheirBagFull  = "partner bag full"
	msgNotTrading    = "not trading"
)

type tradeAsk struct {
	from int64
	at   time.Time
}

// tradeOffer is one side: bag slots with the item each held when offered,
// so the exchange can tell if the bag changed underneath.
type tradeOffer struct {
	slots  []int
	items  []Item
	gold   int
	locked bool
}

// trade is an open window between two players of this world. The world
// goroutine owns it, so the exchange is atomic.
type trade struct {
	a, b  int64
	offer map[int64]*tradeOffer
}

func (t *trade) other(id int64) int64 {
	if id == t.a {
		return t.b
	}
	return t.a
}

func (w *World) onTradeRequest(sess *net.Session, f proto.Frame) {
	var req proto.TradeRequestReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CTradeResult, f.Seq, proto.TradeResult{Msg: msgBadPayload})
		return
	}
	seq := f.Seq
	w.post(func(w *World) {
		msg := w.tradeRequest(w.playerOf(sess), req.TargetID, time.Now())
		_ = sess.Send(proto.CmdS2CTradeResult, seq, proto.TradeResult{OK: msg == msgTradeAsked, Msg: msg})
	})
}

// tradeCheck is what both sides need to start or finish a trade.
func (w *World) tradeCheck(e, t *Entity) string {
	switch {
	case e == nil:
		return msgNotInGame
	case t == nil || t.Kind != "player" || t.ID == e.ID:
		return msgInvalidTarget
	case w.blocked(e.AccountID, t.AccountID):
		return msgInvalidTarget
	case e.Dead || t.Dead:
		return msgDead
	case chebyshevXY(e.X, e.Y, t.X, t.Y) > tradeRange:
		return msgTooFar
	}
	return ""
}

func (w *World) tradeRequest(e *Entity, targetID int64, now time.Time) string {
	t := w.entities[targetID]
	if msg := w.tradeCheck(e, t); msg != "" {
		return msg
	}
	if w.trades[e.ID] != nil || w.trades[t.ID] != nil {
		return msgTrading
	}
	if w.tradeAsks == nil {
		w.tradeAsks = map[int64]tradeAsk{}
	}
	w.tradeAsks[t.ID] = tradeAsk{from: e.ID, at: now}
	w.send(t, proto.CmdS2CTradeRequest, 0, proto.TradeRequest{FromID: e.ID, FromName: e.Name})
	return msgTradeAsked
}

func (w *World) onTradeReply(sess *net.Session, f proto.Frame) {
	var req proto.TradeReplyReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CTradeResult, f.Seq, proto.TradeResult{Msg: msgBadPayload})
		return
	}
	seq := f.Seq
	w.post(func(w *World) {
		msg := w.tradeReply(w.playerOf(sess), req.FromID, req.Accept, time.Now())
		if msg != msgOK {
			_ = sess.Send(proto.CmdS2CTradeResult, seq, proto.TradeResult{Msg: msg})
		}
	})
}

func (w *World) tradeReply(e *Entity, fromID int64, accept bool, now time.Time) string {
	if e == nil {
		return msgNotInGame
	}
	ask, ok := w.tradeAsks[e.ID]
	if !ok || ask.from != fromID || now.Sub(ask.at) > tradeAskTTL {
		return msgNoTradeAsk
	}
	delete(w.tradeAsks, e.ID)
	from := w.entities[fromID]
	if !accept {
		w.send(from, proto.CmdS2CTradeResult, 0, proto.TradeResult{Msg: msgTradeDeclined})
		return msgOK
	}
	if msg := w.tradeCheck(e, from); msg != "" {
		return msg
	}
	if w.trades[e.ID] != nil || w.trades[from.ID] != nil {
		return msgTrading
	}
	t := &trade{a: from.ID, b: e.ID, offer: map[int64]*tradeOffer{from.ID: {}, e.ID: {}}}
	if w.trades == nil {
		w.trades = map[int64]*trade{}
	}
	w.trades[from.ID] = t
	w.trades[e.ID] = t
	w.sendTrade(t)
	return msgOK
}

func (w *World) onTradeOffer(sess *net.Session, f proto.Frame) {
	var req proto.TradeOfferReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CTradeResult, f.Seq, proto.TradeResult{Msg: msgBadPayload})
		return
	}
	seq := f.Seq
	w.post(func(w *World) {
		if msg := w.tradeOffer(w.playerOf(sess), req.Slots, req.Gold); msg != "" {
			_ = sess.Send(proto.CmdS2CTradeResult, seq, proto.TradeResult{Msg: msg})
		}
	})
}

// tradeOffer replaces e's offer and unlocks both sides.
func (w *World) tradeOffer(e *Entity, slots []int, gold int) string {
	if e == nil {
		return msgNotInGame
	}
	t := w.trades[e.ID]
	if t == nil {
		return msgNotTrading
	}
	if len(slots) > tradeMaxItem || gold < 0 || gold > e.Gold {
		return msgBadSlot
	}
	o := &tradeOffer{gold: gold}
	for _, s := range slots {
		if s < 0 || s >= bagCapacity(e) || slotEmpty(e.Inv[s]) || slices.Contains(o.slots, s) {
			return msgBadSlot
		}
		o.slots = append(o.slots, s)
		o.items = append(o.items, e.Inv[s])
	}
	t.offer[e.ID] = o
	t.offer[t.other(e.ID)].locked = false
	w.sendTrade(t)
	return ""
}

func (w *World) onTradeLock(sess *net.Session, f proto.Frame) {
	seq := f.Seq
	w.post(func(w *World) {
		if msg := w.tradeLock(w.playerOf(sess)); msg != "" {
			_ = sess.Send(proto.CmdS2CTradeResult, seq, proto.TradeResult{Msg: msg})
		}
	})
}

// tradeLock marks e ready; when both are, the exchange runs.
func (w *World) tradeLock(e *Entity) string {
	if e == nil {
		return msgNotInGame
	}
	t := w.trades[e.ID]
	if t == nil {
		return msgNotTrading
	}
	t.offer[e.ID].locked = true
	if !t.offer[t.a].locked || !t.offer[t.b].locked {
		w.sendTrade(t)
		return ""
	}
	if msg := w.exchange(t); msg != "" {
		w.closeTrade(t, msg)
		return ""
	}
	w.closeTrade(t, msgOK)
	return ""
}

func (w *World) onTradeCancel(sess *net.Session, f proto.Frame) {
	w.post(func(w *World) {
		if e := w.playerOf(sess); e != nil {
			w.cancelTrade(e.ID)
		}
	})
}

// cancelTrade closes e's trade window (cancel, leave, death, map change).
func (w *World) cancelTrade(id int64) {
	if t := w.trades[id]; t != nil {
		w.closeTrade(t, msgTradeCanceled)
	}
	delete(w.tradeAsks, id)
}

// exchange checks both offers against the bags as they are now and swaps
// them, all or nothing. Both players are saved right away.
func (w *World) exchange(t *trade) string {
	a, b := w.entities[t.a], w.entities[t.b]
	if msg := w.tradeCheck(a, b); msg != "" {
		return msg
	}
	oa, ob := t.offer[t.a], t.offer[t.b]
	for _, side := range []struct {
		e *Entity
		o *tradeOffer
	}{{a, oa}, {b, ob}} {
		if side.o.gold > side.e.Gold {
			return msgTradeChanged
		}
		for i, s := range side.o.slots {
			if !sameItem(side.e.Inv[s], side.o.items[i]) {
				return msgTradeChanged
			}
		}
	}
	// Try the result on copies first: each bag minus what it gives, plus
	// what it gets, must fit.
	nextA, nextB := a.Inv, b.Inv
	for _, s := range oa.slots {
		nextA[s] = Item{}
	}
	for _, s := range ob.slots {
		nextB[s] = Item{}
	}
	for _, it := range ob.items {
		if !w.addInto(nextA[:bagCapacity(a)], it) {
			return msgBagFull
		}
	}
	for _, it := range oa.items {
		if !w.addInto(nextB[:bagCapacity(b)], it) {
			return msgTheirBagFull
		}
	}
	a.Inv, b.Inv = nextA, nextB
	for _, it := range ob.items {
		a.collectItem(it.TplID)
	}
	for _, it := range oa.items {
		b.collectItem(it.TplID)
	}
	a.Gold += ob.gold - oa.gold
	b.Gold += oa.gold - ob.gold
	for _, e := range []*Entity{a, b} {
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		w.savePlayer(e)
	}
	w.log.Info("trade", "a", a.Name, "b", b.Name, "aItems", len(oa.items), "aGold", oa.gold, "bItems", len(ob.items), "bGold", ob.gold)
	return ""
}

func sameItem(x, y Item) bool {
	return x.Pity == y.Pity && x.Reforge == y.Reforge && x.TplID == y.TplID && x.Count == y.Count && x.Level == y.Level && slices.Equal(x.Exc, y.Exc)
}

// closeTrade ends the window for both: 1069 open=false, then 1070 with the
// outcome (msgOK when the exchange went through).
func (w *World) closeTrade(t *trade, msg string) {
	delete(w.trades, t.a)
	delete(w.trades, t.b)
	for _, id := range []int64{t.a, t.b} {
		w.sendID(id, proto.CmdS2CTradeState, 0, proto.TradeState{Open: false})
		w.sendID(id, proto.CmdS2CTradeResult, 0, proto.TradeResult{OK: msg == msgOK, Msg: msg})
	}
}

// sendTrade shows each side its own offer on the left and the partner's on the right.
func (w *World) sendTrade(t *trade) {
	for _, id := range []int64{t.a, t.b} {
		other := t.other(id)
		partner := w.entities[other]
		name := ""
		if partner != nil {
			name = partner.Name
		}
		w.sendID(id, proto.CmdS2CTradeState, 0, proto.TradeState{
			Open: true, PartnerID: other, PartnerName: name,
			Mine: tradeSideOf(t.offer[id]), Theirs: tradeSideOf(t.offer[other]),
		})
	}
}

func tradeSideOf(o *tradeOffer) proto.TradeSide {
	side := proto.TradeSide{Items: []proto.InvSlot{}, Gold: o.gold, Locked: o.locked}
	for i, it := range o.items {
		side.Items = append(side.Items, proto.InvSlot{Slot: o.slots[i], TplID: it.TplID, Count: it.Count, Lvl: it.Level, Exc: it.Exc})
	}
	return side
}
