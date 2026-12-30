package game

import (
	"crypto/sha256"
	"encoding/json"
	"fmt"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

const essenceID = 211

type SalvageRules struct {
	Common, Blue, PerLevel int
	Shop                   []proto.EssenceOffer
}

func (c *Content) loadSalvage(path string) error {
	r := &c.Salvage
	if err := readYAML(path, r); err != nil {
		return err
	}
	if c.Items[essenceID].Type != "essence" || r.Common < 1 || r.Blue <= r.Common || r.PerLevel < 1 || r.PerLevel > 10 || r.Blue+9*r.PerLevel > stackMax || len(r.Shop) == 0 {
		return fmt.Errorf("invalid salvage rules: %s", path)
	}
	seen := map[int]bool{}
	for _, o := range r.Shop {
		t := c.Items[o.Tpl].Type
		if seen[o.Tpl] || (t != "jewel" && t != "charm") || o.Cost < 1 || o.Cost > bagSize*stackMax {
			return fmt.Errorf("invalid salvage offer: %v", o)
		}
		seen[o.Tpl] = true
	}
	return nil
}

func (w *World) salvageView(e *Entity) proto.SalvageResult {
	r := w.content.Salvage
	v := proto.SalvageResult{Shop: r.Shop, Pieces: []proto.SalvagePiece{}}
	for i, it := range bagItems(e) {
		if it.TplID == essenceID && it.Count > 0 {
			v.Balance += it.Count
		}
		t := w.content.Items[it.TplID]
		if t.Type != "equip" {
			continue
		}
		if it.Count != 1 || it.Level < 0 || it.Level >= 10 || it.Luck || it.Pity != 0 || it.Reforge != nil || len(it.Exc) != 0 || t.Slot == "wings" || t.Price <= 0 {
			v.Protected++
			continue
		}
		base := r.Common
		if it.Level >= 7 {
			base = r.Blue
		}
		v.Pieces = append(v.Pieces, proto.SalvagePiece{Slot: i, Tpl: it.TplID, Level: it.Level, Yield: base + it.Level*r.PerLevel})
	}
	data, _ := json.Marshal(v)
	v.Token = fmt.Sprintf("%x", sha256.Sum256(data))
	return v
}

// spendEssence consumes visible stacks on a staged player copy only.
func spendEssence(e *Entity, cost int) bool {
	for i, it := range bagItems(e) {
		if it.TplID != essenceID || it.Count <= 0 {
			continue
		}
		n := min(it.Count, cost)
		e.Inv[i].Count -= n
		cost -= n
		if e.Inv[i].Count == 0 {
			e.Inv[i] = Item{}
		}
		if cost == 0 {
			return true
		}
	}
	return false
}

func (w *World) trySalvage(e *Entity, q proto.SalvageReq) proto.SalvageResult {
	if e == nil || e.Kind != "player" {
		return proto.SalvageResult{Msg: msgNotInGame}
	}
	v := w.salvageView(e)
	fail := func(msg string) proto.SalvageResult { v.Msg = msg; return v }
	if q.Action == "view" {
		v.OK = true
		return v
	}
	if e.Dead || w.trades[e.ID] != nil {
		return fail("死亡或交易中无法操作")
	}
	if q.Token != v.Token {
		return fail("背包或报价已变化，请重新选择")
	}
	// Inv is a fixed array and addItem's codex discovery is copy-on-write.
	next := *e
	var msg string
	switch q.Action {
	case "break":
		if len(q.Slots) == 0 || len(q.Slots) > len(v.Pieces) {
			return fail(msgBadSlot)
		}
		var yields [bagSize]int
		for _, p := range v.Pieces {
			if p.Level < 7 || q.Blue {
				yields[p.Slot] = p.Yield
			}
		}
		total := 0
		for _, i := range q.Slots {
			if i < 0 || i >= len(yields) || yields[i] == 0 {
				return fail("装备受保护或重复选择")
			}
			total += yields[i]
			yields[i] = 0
			next.Inv[i] = Item{}
		}
		if !w.addItem(&next, Item{TplID: essenceID, Count: total}) {
			return fail(msgBagFull)
		}
		msg = fmt.Sprintf("分解 %d 件 · 精华 +%d", len(q.Slots), total)
	case "buy":
		cost := 0
		for _, o := range v.Shop {
			if o.Tpl == q.Tpl {
				cost = o.Cost
			}
		}
		if cost == 0 {
			return fail(msgBadPayload)
		}
		if !spendEssence(&next, cost) {
			return fail("装备精华不足")
		}
		if !w.addItem(&next, Item{TplID: q.Tpl, Count: 1}) {
			return fail(msgBagFull)
		}
		msg = "兑换成功 · " + w.content.Items[q.Tpl].Name + " ×1"
	default:
		return fail(msgBadPayload)
	}
	if w.persistBag(&next) != nil {
		return fail("保存失败，请重试")
	}
	*e = next
	v = w.salvageView(e)
	v.OK = true
	v.Msg = msg
	return v
}

func (w *World) onSalvage(sess *net.Session, f proto.Frame) {
	var q proto.SalvageReq
	if json.Unmarshal(f.Payload, &q) != nil {
		_ = sess.Send(proto.CmdS2CSalvageResult, f.Seq, proto.SalvageResult{Msg: msgBadPayload})
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(sess)
		v := w.trySalvage(e, q)
		_ = sess.Send(proto.CmdS2CSalvageResult, f.Seq, v)
		if v.OK && q.Action != "view" {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
	})
}
