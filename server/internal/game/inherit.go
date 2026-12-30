package game

import (
	"crypto/sha256"
	"encoding/json"
	"fmt"
	"slices"
	"strings"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

type InheritRules struct {
	Source        string
	ExcellentCap  int `yaml:"excellentCap"`
	Jewel         int
	GoldPerUnit   int `yaml:"goldPerUnit"`
	UnitsPerJewel int `yaml:"unitsPerJewel"`
}

func (c *Content) loadInherit(path string) error {
	r := &c.Inherit
	if err := readYAML(path, r); err != nil {
		return err
	}
	if (r.Source != "reset" && r.Source != "consume") ||
		r.ExcellentCap < 1 || r.ExcellentCap > min(len(weaponExc), len(armorExc)) ||
		c.Items[r.Jewel].Type != "jewel" || r.GoldPerUnit < 1 || r.GoldPerUnit > 10000000 ||
		r.UnitsPerJewel < 1 || r.UnitsPerJewel > 100 {
		return fmt.Errorf("invalid inheritance rules: %s", path)
	}
	return nil
}

func (w *World) inheritSlot(slot int, it Item) proto.InvSlot {
	n := w.gemSlots(it)
	return proto.InvSlot{Pity: it.Pity, Slot: slot, TplID: it.TplID, Count: it.Count, Lvl: it.Level, Exc: it.Exc, Luck: it.Luck, GemSlots: &n}
}

// Plan on a private bag snapshot. Exc slices and reforge pointers initially
// alias live items, so build fresh slices and never mutate reforge state.
func (w *World) tryInherit(e *Entity, q proto.InheritReq) proto.InheritResult {
	fail := func(msg string) proto.InheritResult { return proto.InheritResult{Msg: msg} }
	if e == nil || e.Kind != "player" {
		return fail(msgNotInGame)
	}
	if e.Dead || w.trades[e.ID] != nil {
		return fail("死亡或交易中无法传承")
	}
	if q.Action != "preview" && q.Action != "confirm" {
		return fail(msgBadPayload)
	}
	if q.Source == q.Target || min(q.Source, q.Target) < 0 || max(q.Source, q.Target) >= bagCapacity(e) {
		return fail(msgBadSlot)
	}
	next := *e
	a, b := &next.Inv[q.Source], &next.Inv[q.Target]
	tpl := w.content.Items[a.TplID]
	if tpl.Slot == "" || tpl.Slot != w.content.Items[b.TplID].Slot {
		return fail("请选择同部位装备")
	}
	for _, it := range []*Item{a, b} {
		if it.Count != 1 || len(excPool(w.content.Items[it.TplID])) == 0 || it.Level < 0 || it.Level > maxEnhance {
			return fail("仅支持背包中的非翅膀装备")
		}
		if it.Reforge != nil && len(it.Reforge.Pending) > 0 {
			return fail("请先处理洗练结果")
		}
	}
	if a.Level < b.Level {
		return fail("目标强化等级更高")
	}
	r := w.content.Inherit
	units := a.Level - b.Level
	b.Level, a.Level = a.Level, 0
	b.Exc = slices.Clone(b.Exc)
	options, gems := 0, 0
	for _, code := range b.Exc {
		if validExc(tpl, code) {
			options++
		}
		if w.gemID(code) != 0 {
			gems++
		}
	}
	seedOccupied := upgradeRank(*b, "socket") > 0
	var kept []string
	for _, code := range a.Exc {
		switch {
		case validExc(tpl, code) && options < r.ExcellentCap && !slices.Contains(b.Exc, code):
			options++
		case q.Sockets && w.gemID(code) != 0:
			gems++
		case q.Sockets && strings.HasPrefix(code, "socket:"):
			if seedOccupied {
				return fail("目标已有种子孔，请先卸孔")
			}
		default:
			kept = append(kept, code)
			continue
		}
		b.Exc = append(b.Exc, code)
		units++
	}
	if gems > w.gemSlots(*b) {
		return fail("目标宝石孔不足")
	}
	if units == 0 {
		return fail("没有可传承的提升")
	}
	a.Exc = kept
	if r.Source == "consume" {
		*a = Item{}
	}
	p := proto.InheritPreview{
		Source: w.inheritSlot(q.Source, *a), Target: w.inheritSlot(q.Target, *b),
		Cap: r.ExcellentCap, Gold: units * r.GoldPerUnit, Jewel: r.Jewel,
		Count: (units + r.UnitsPerJewel - 1) / r.UnitsPerJewel,
	}
	// Revision, not authority: bind both originals, socket choice and exact quote.
	data, _ := json.Marshal([]any{e.Inv[q.Source], e.Inv[q.Target], q.Sockets, p})
	p.Token = fmt.Sprintf("%x", sha256.Sum256(data))
	if q.Action == "preview" {
		return proto.InheritResult{OK: true, Preview: &p}
	}
	if q.Token != p.Token {
		return fail("装备或费用已变化，请重新预览")
	}
	if next.Gold < p.Gold {
		return fail("金币不足")
	}
	for i := 0; i < p.Count; i++ {
		if !consumeOne(&next, p.Jewel) {
			return fail("宝石不足")
		}
	}
	next.Gold -= p.Gold
	if w.persistBag(&next) != nil {
		return fail("保存失败，请重试")
	}
	*e = next
	return proto.InheritResult{OK: true, Msg: "装备传承成功"}
}

func (w *World) onInherit(sess *net.Session, f proto.Frame) {
	var q proto.InheritReq
	if json.Unmarshal(f.Payload, &q) != nil {
		_ = sess.Send(proto.CmdS2CInheritResult, f.Seq, proto.InheritResult{Msg: msgBadPayload})
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(sess)
		res := w.tryInherit(e, q)
		_ = sess.Send(proto.CmdS2CInheritResult, f.Seq, res)
		if res.OK && q.Action == "confirm" {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
	})
}
