package game

import (
	"encoding/json"
	"fmt"
	"hash/crc32"
	"math/bits"
	"slices"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type ReforgeRules struct {
	Tiers          []struct{ Level, Gold, Jewel, Count int }
	High           []string
	LockMultiplier int `yaml:"lockMultiplier"`
	PityStep       int `yaml:"pityStep"`
	PityCap        int `yaml:"pityCap"`
}

func (c *Content) loadReforge(path string) error {
	r := &c.Reforge
	if err := readYAML(path, r); err != nil {
		return err
	}
	if len(r.Tiers) == 0 || r.Tiers[0].Level != 0 || r.LockMultiplier < 2 || r.LockMultiplier > 10 || min(r.PityCap, r.PityStep) < 1 || max(r.PityCap, r.PityStep) > 100 {
		return fmt.Errorf("invalid reforge rules: %s", path)
	}
	last := -1
	for _, t := range r.Tiers {
		if t.Level <= last || t.Level > maxEnhance || t.Gold < 1 || t.Gold > 10000000 || t.Count < 1 || t.Count > 100 || c.Items[t.Jewel].Type != "jewel" {
			return fmt.Errorf("invalid reforge tier %+v", t)
		}
		last = t.Level
	}
	for _, pool := range [][]string{weaponExc, armorExc} {
		n := 0
		for _, code := range pool {
			if slices.Contains(r.High, code) {
				n++
			}
		}
		if n < 2 || n >= len(pool) {
			return fmt.Errorf("invalid premium options for %v", pool)
		}
	}
	return nil
}

func (w *World) reforgeView(it Item) *proto.ReforgeView {
	if w.content == nil || len(it.Exc) == 0 || it.Count != 1 {
		return nil
	}
	tpl := w.content.Items[it.TplID]
	if !slices.ContainsFunc(it.Exc, func(c string) bool { return validExc(tpl, c) }) {
		return nil
	}
	r := w.content.Reforge
	if len(r.Tiers) == 0 {
		return nil
	}
	v := &proto.ReforgeView{LockMultiplier: r.LockMultiplier, PityCap: r.PityCap}
	for _, t := range r.Tiers {
		if it.Level >= t.Level {
			v.Gold, v.Jewel, v.Count = t.Gold, t.Jewel, t.Count
		}
	}
	if s := it.Reforge; s != nil {
		v.Lock, v.Pity, v.Pending = s.Lock, s.Pity, s.Pending
	}
	// Optimistic UI revision only. All prices and outcomes are computed here.
	v.Token = fmt.Sprintf("%08x", crc32.ChecksumIEEE([]byte(fmt.Sprint(it.Exc, v))))
	return v
}

// Enumerate subsets of the five-option pool. Never charge for a permutation
// of the original set; a locked premium is not itself a pity hit.
func (w *World) rollReforge(pool, old []string, lock string, pity int, previous ...string) *store.ReforgeState {
	r := w.content.Reforge
	var outcomes []*store.ReforgeState
	var weights []int
	total := 0
	for mask := 1; mask < 1<<len(pool); mask++ {
		if bits.OnesCount(uint(mask)) != len(old) {
			continue
		}
		s := &store.ReforgeState{Lock: lock, Pity: min(pity+1, r.PityCap)}
		changed, hit := false, false
		for i, c := range pool {
			if mask&(1<<i) == 0 {
				continue
			}
			s.Pending = append(s.Pending, c)
			changed = changed || !slices.Contains(old, c)
			hit = hit || (c != lock && slices.Contains(r.High, c))
		}
		if !changed || slices.Equal(s.Pending, previous) || (lock != "" && !slices.Contains(s.Pending, lock)) {
			continue
		}
		weight := 1
		if hit {
			weight += pity * r.PityStep
			s.Pity = 0
		}
		total += weight
		outcomes = append(outcomes, s)
		weights = append(weights, total)
	}
	if total == 0 {
		return nil
	}
	pick := w.rollIntn(total)
	for i, n := range weights {
		if pick < n {
			return outcomes[i]
		}
	}
	return nil
}

func (w *World) tryReforge(e *Entity, q proto.ReforgeReq) proto.ReforgeResult {
	fail := func(msg string) proto.ReforgeResult { return proto.ReforgeResult{Slot: q.Slot, Msg: msg} }
	if e == nil || e.Kind != "player" {
		return fail(msgNotInGame)
	}
	if e.Dead || w.trades[e.ID] != nil {
		return fail("死亡或交易中无法洗练")
	}
	if q.Slot < 0 || q.Slot >= bagCapacity(e) {
		return fail(msgBadSlot)
	}
	next := *e
	it := &next.Inv[q.Slot]
	v := w.reforgeView(*it)
	if it.TplID != q.ItemID || v == nil || q.Token != v.Token {
		return fail("装备已变化，请重新选择")
	}
	tpl := w.content.Items[it.TplID]
	var old []string
	for _, c := range it.Exc {
		if validExc(tpl, c) {
			old = append(old, c)
		}
	}
	var msg string
	switch q.Action {
	case "preview", "reroll":
		if q.Action == "reroll" {
			if len(v.Pending) != len(old) || q.Lock != v.Lock {
				return fail("洗练结果或锁定已变化")
			}
		} else if len(v.Pending) > 0 {
			return fail("请先处理上次洗练")
		}
		mult := 1
		if q.Lock != "" {
			if len(old) < 2 || !slices.Contains(old, q.Lock) {
				return fail("锁定无效")
			}
			mult = v.LockMultiplier
		}
		if next.Gold < v.Gold*mult {
			return fail("金币不足")
		}
		for i := 0; i < v.Count*mult; i++ {
			if !consumeOne(&next, v.Jewel) {
				return fail("宝石不足")
			}
		}
		next.Gold -= v.Gold * mult
		it.Reforge = w.rollReforge(excPool(tpl), old, q.Lock, v.Pity, v.Pending...)
		if it.Reforge == nil {
			return fail("无可替换词条")
		}
		msg = "已消耗材料，请选择保留或替换"
	case "confirm", "keep":
		if len(v.Pending) == 0 {
			return fail("暂无洗练结果")
		}
		if q.Action == "confirm" {
			if len(v.Pending) != len(old) {
				return fail("词条数量已变化")
			}
			it.Exc = slices.Clone(it.Exc)
			j := 0
			for i, c := range it.Exc {
				if validExc(tpl, c) {
					code := v.Pending[j]
					if !validExc(tpl, code) || slices.Contains(v.Pending[:j], code) {
						return fail("词条无效")
					}
					it.Exc[i] = code
					j++
				}
			}
			msg = "已替换卓越属性"
		} else {
			msg = "已保留原属性"
		}
		it.Reforge = &store.ReforgeState{Pity: v.Pity}
	default:
		return fail(msgBadPayload)
	}
	if w.persistBag(&next) != nil {
		return fail("保存失败，请重试")
	}
	*e = next
	return proto.ReforgeResult{OK: true, Slot: q.Slot, Msg: msg}
}

func (w *World) onReforge(sess *net.Session, f proto.Frame) {
	var q proto.ReforgeReq
	if json.Unmarshal(f.Payload, &q) != nil {
		_ = sess.Send(proto.CmdS2CReforgeResult, f.Seq, proto.ReforgeResult{Msg: msgBadPayload})
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(sess)
		res := w.tryReforge(e, q)
		_ = sess.Send(proto.CmdS2CReforgeResult, f.Seq, res)
		// InventorySync recomputes bag power deltas; worn stats change only on equip.
		if res.OK {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
	})
}
