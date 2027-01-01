package game

import (
	"crypto/sha256"
	"encoding/json"
	"fmt"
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
		res := w.recycleBatch(e, req)
		_ = sess.Send(proto.CmdS2CRecycleResult, f.Seq, res)
		if res.OK {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
	})
}

func (w *World) tryRecycle(e *Entity, quality string) proto.RecycleResult {
	return w.recycleBatch(e, proto.RecycleReq{Quality: quality})
}

func bagToken(e *Entity) string {
	if e == nil {
		return ""
	}
	data, _ := json.Marshal(bagItems(e))
	return fmt.Sprintf("%x", sha256.Sum256(data))
}

func (w *World) recycleBatch(e *Entity, req proto.RecycleReq) proto.RecycleResult {
	quality := req.Quality
	sellOnly := quality == "sell"
	switch {
	case e == nil || e.Kind != "player":
		return proto.RecycleResult{Msg: msgNotInGame}
	case e.Dead:
		return proto.RecycleResult{Msg: msgDead}
	case w.trades[e.ID] != nil:
		return proto.RecycleResult{Msg: "交易中不能回收"}
	case sellOnly:
		if _, msg := w.shopNPC(e, req.NpcID); msg != "" {
			return proto.RecycleResult{Msg: msg}
		}
	case quality != "white" && quality != "white_blue" && quality != "pick_white" && quality != "pick_white_blue":
		return proto.RecycleResult{Msg: msgBadPayload}
	}

	// Distinct quality names make older servers fail closed rather than recycle all pages.
	scoped := quality != "white" && quality != "white_blue"
	var selected [bagSize]bool
	if scoped {
		if len(req.Slots) == 0 || len(req.Slots) > bagCapacity(e) || req.Token != bagToken(e) {
			return proto.RecycleResult{Msg: "背包已变化，请重新确认"}
		}
		for _, slot := range req.Slots {
			if slot < 0 || slot >= bagCapacity(e) || selected[slot] {
				return proto.RecycleResult{Msg: msgBadPayload}
			}
			selected[slot] = true
		}
	} else if req.Slots != nil || req.Token != "" {
		return proto.RecycleResult{Msg: msgBadPayload}
	}
	// Inv is a fixed array. Only replace cells and scalar stats on the copy;
	// never mutate shared option slices or equipped items.
	next := *e
	var res proto.RecycleResult
	for slot, it := range bagItems(e) {
		if scoped && (!selected[slot] || it.Luck || it.Reforge != nil || it.Pity != 0 || (sellOnly && it.Level != 0)) {
			continue
		}
		// Match MuTheme.item_quality_kind: blue starts at +7; protect all options.
		if it.Count != 1 || len(it.Exc) != 0 || it.Level < 0 || it.Level > maxEnhance {
			continue
		}
		if it.Level >= 7 && (quality == "white" || quality == "pick_white") {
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
		if sellOnly {
			next.recordSale(it, sell)
		}
		next.Inv[slot] = Item{}
	}
	if scoped && res.Count != len(req.Slots) {
		return proto.RecycleResult{Msg: msgBadPayload}
	}
	if res.Count == 0 {
		return proto.RecycleResult{Msg: "没有符合条件的装备"}
	}
	res.Gold = next.Gold - e.Gold
	next.ach.Earned += res.Gold
	if sellOnly {
		if err := w.persistBag(&next); err != nil {
			return proto.RecycleResult{Msg: "保存失败，请重试"}
		}
		*e = next
		res.OK, res.Sold, res.Exp, res.Msg = true, true, 0, msgOK
		return res
	}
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
