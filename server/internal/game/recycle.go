package game

import (
	"encoding/json"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

func (w *World) onRecycle(sess *net.Session, f proto.Frame) {
	var req proto.RecycleReq
	if json.Unmarshal(f.Payload, &req) != nil {
		_ = sess.Send(proto.CmdS2CRecycleResult, f.Seq, proto.RecycleResult{Msg: msgBadPayload})
		return
	}
	w.post(func(w *World) {
		e := w.playerBySession(sess.ID())
		res := w.tryRecycle(e, req.Quality)
		_ = sess.Send(proto.CmdS2CRecycleResult, f.Seq, res)
		if res.OK {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
	})
}

func (w *World) tryRecycle(e *Entity, quality string) proto.RecycleResult {
	switch {
	case e == nil || e.Kind != "player":
		return proto.RecycleResult{Msg: msgNotInGame}
	case e.Dead:
		return proto.RecycleResult{Msg: msgDead}
	case w.trades[e.ID] != nil:
		return proto.RecycleResult{Msg: "交易中不能回收"}
	case quality != "white" && quality != "white_blue":
		return proto.RecycleResult{Msg: msgBadPayload}
	}

	// Inv is a fixed array. Only replace cells and scalar stats on the copy;
	// never mutate shared option slices or equipped items.
	next := *e
	var res proto.RecycleResult
	for slot, it := range bagItems(e) {
		// Match MuTheme.item_quality_kind: blue starts at +7; protect all options.
		if it.Count != 1 || len(it.Exc) != 0 || it.Level < 0 || it.Level > maxEnhance {
			continue
		}
		if it.Level >= 7 && quality == "white" {
			continue
		}
		tpl, ok := w.itemTpl(it.TplID)
		if !ok || tpl.Type != "equip" || tpl.Price <= 0 {
			continue
		}
		// Per piece: shop sell price = floor(price/2); EXP = 1 + enhancement
		// + floor(sell/1000), capped at 25. Mirrored in BagPanel.recycle_preview.
		sell := tpl.Price / 2
		next.Gold, ok = addGold(next.Gold, sell)
		if !ok {
			return proto.RecycleResult{Msg: msgBadCount}
		}
		res.Exp += min(25, 1+it.Level+sell/1000)
		res.Count++
		next.Inv[slot] = Item{}
	}
	if res.Count == 0 {
		return proto.RecycleResult{Msg: "没有符合条件的装备"}
	}
	res.Gold = next.Gold - e.Gold
	next.ach.Earned += res.Gold
	leveled := w.applyExp(&next, res.Exp)
	chainChanged := w.advanceChain(&next, "recycle", time.Now())
	changed := w.advanceDaily(&next, "recycle")
	if err := w.persistBag(&next); err != nil {
		return proto.RecycleResult{Msg: "保存失败，请重试"}
	}
	*e = next
	if chainChanged {
		w.send(e, proto.CmdS2CChain, 0, w.chainState(e, ""))
	}
	if changed {
		w.sendDaily(e)
	}
	w.sendExpGain(e, leveled)
	res.OK, res.Msg = true, msgOK
	return res
}
