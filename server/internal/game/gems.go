package game

import (
	"encoding/json"
	"fmt"
	"slices"
	"strconv"
	"strings"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

type GemRules struct {
	Levels               []int
	ExcellentBonus       int `yaml:"excellentBonus"`
	UnsocketGold         int `yaml:"unsocketGold"`
	Boss, Tower, Dungeon int
	Colors               []struct {
		First      int
		Name, Stat string
		Values     []int
	}
}

type GemInfo struct {
	Stat  string `json:"stat"`
	Tier  int    `json:"tier"`
	Value int    `json:"value"`
}

func (c *Content) loadGems(path string) error {
	// Fail closed: silently disabling the templates would strip saved stones.
	r := &c.Gems
	if err := readYAML(path, r); err != nil {
		return err
	}
	if r.UnsocketGold <= 0 || len(r.Levels) != 3 || r.ExcellentBonus < 0 || r.ExcellentBonus > 3 || len(r.Colors) != 4 || min(r.Boss, r.Tower, r.Dungeon) < 0 || max(r.Boss, r.Tower, r.Dungeon) > 100 {
		return fmt.Errorf("invalid gem rules in %s", path)
	}
	for i, v := range r.Levels {
		if v < 0 || v > maxEnhance || (i > 0 && r.Levels[i-1] >= v) {
			return fmt.Errorf("invalid gem thresholds")
		}
	}
	stats := map[string]bool{"atk": true, "def": true, "hp": true, "crit": true}
	for _, color := range r.Colors {
		if !stats[color.Stat] || color.Name == "" || len(color.Values) != 5 || color.First <= 0 {
			return fmt.Errorf("invalid gem color %s", color.Name)
		}
		delete(stats, color.Stat)
		for i, v := range color.Values {
			id := color.First + i
			if _, exists := c.Items[id]; exists || v <= 0 || (i > 0 && color.Values[i-1] >= v) {
				return fmt.Errorf("invalid gem template %d", id)
			}
			c.Items[id] = ItemTpl{TplID: id, Name: fmt.Sprintf("%s · %d阶", color.Name, i+1), Type: "jewel", Gem: &GemInfo{color.Stat, i + 1, v}}
		}
	}
	return nil
}

func (w *World) rollGem(items []int, pct int) []int {
	if pct > 0 && w.rollIntn(100) < pct {
		colors := w.content.Gems.Colors
		items = append(items, colors[w.rollIntn(len(colors))].First)
	}
	return items
}

func (w *World) gemSlots(it Item) int {
	tpl, ok := w.itemTpl(it.TplID)
	if !ok || tpl.Type != "equip" {
		return 0
	}
	r := &w.content.Gems
	n := 0
	if isExcellentGear(it) {
		n = r.ExcellentBonus
	}
	for _, level := range r.Levels {
		if it.Level >= level {
			n++
		}
	}
	return min(3, n)
}

// Ordered, repeatable instance options follow the item through mail, market,
// vault and trade. A level loss suspends trailing gems but never deletes them.
func (w *World) gemID(code string) int {
	s, ok := strings.CutPrefix(code, "gem:")
	if !ok {
		return 0
	}
	id, err := strconv.Atoi(s)
	if err != nil || code != upgradeCode("gem", id) {
		return 0
	}
	if tpl, _ := w.itemTpl(id); tpl.Gem != nil {
		return id
	}
	return 0
}

func (w *World) onGem(sess *net.Session, f proto.Frame) {
	var req proto.GemReq
	if json.Unmarshal(f.Payload, &req) != nil {
		_ = sess.Send(proto.CmdS2CGemResult, f.Seq, proto.GemResult{Msg: msgBadPayload})
		return
	}
	w.post(func(w *World) {
		e := w.playerBySession(sess.ID())
		res := w.tryGem(e, req)
		_ = sess.Send(proto.CmdS2CGemResult, f.Seq, res)
		if res.OK {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
	})
}

func (w *World) tryGem(e *Entity, q proto.GemReq) proto.GemResult {
	fail := func(msg string) proto.GemResult { return proto.GemResult{Msg: msg} }
	if e == nil || e.Kind != "player" {
		return fail(msgNotInGame)
	}
	if e.Dead {
		return fail(msgDead)
	}
	if w.trades[e.ID] != nil {
		return fail("交易中不能操作宝石")
	}
	gem, ok := w.itemTpl(q.GemID)
	if q.Action != "extractAll" && (!ok || gem.Gem == nil) {
		return fail("无效宝石")
	}
	next := *e
	var msg string
	if q.Action == "combine" {
		if gem.Gem.Tier >= 5 {
			return fail("已达最高阶")
		}
		for i := 0; i < 3; i++ {
			if !consumeOne(&next, q.GemID) {
				return fail("需要三颗同种同阶宝石")
			}
		}
		if !w.addItem(&next, Item{TplID: q.GemID + 1, Count: 1}) {
			return fail(msgBagFull)
		}
		msg = "合成成功 · " + w.content.Items[q.GemID+1].Name
	} else {
		if q.Slot < 0 || q.Slot >= bagCapacity(e) {
			return fail(msgBadSlot)
		}
		it := &next.Inv[q.Slot]
		tpl, _ := w.itemTpl(it.TplID)
		if tpl.Type != "equip" || it.Count != 1 || it.TplID != q.ItemID {
			return fail("请重新选择背包装备")
		}
		var indices []int
		for i, code := range it.Exc {
			if w.gemID(code) != 0 {
				indices = append(indices, i)
			}
		}
		code := upgradeCode("gem", q.GemID)
		switch q.Action {
		case "socket":
			if len(indices) >= w.gemSlots(*it) {
				return fail("没有空孔")
			}
			if !consumeOne(&next, q.GemID) {
				return fail("宝石不足")
			}
			it.Exc = append(slices.Clone(it.Exc), code)
			next.ach.Socketed = true
			msg = "镶嵌成功"
		case "extractAll":
			if len(indices) == 0 || len(indices) != len(q.Expected) {
				return fail("孔位已变化，请重新选择")
			}
			cost := w.content.Gems.UnsocketGold * len(indices)
			if next.Gold < cost {
				return fail("金币不足")
			}
			for j, i := range indices {
				id := w.gemID(it.Exc[i])
				if id != q.Expected[j] {
					return fail("孔位已变化，请重新选择")
				}
				if !w.addItem(&next, Item{TplID: id, Count: 1}) {
					return fail(msgBagFull)
				}
			}
			it.Exc = slices.DeleteFunc(slices.Clone(it.Exc), func(s string) bool { return w.gemID(s) != 0 })
			next.Gold -= cost
			msg = fmt.Sprintf("已返还 %d 颗宝石", len(indices))
		case "unsocket":
			if q.Index < 0 || q.Index >= len(indices) || it.Exc[indices[q.Index]] != code {
				return fail("请重新选择宝石")
			}
			cost := w.content.Gems.UnsocketGold
			if next.Gold < cost {
				return fail("金币不足")
			}
			if !w.addItem(&next, Item{TplID: q.GemID, Count: 1}) {
				return fail(msgBagFull)
			}
			next.Gold -= cost
			i := indices[q.Index]
			it.Exc = slices.Delete(slices.Clone(it.Exc), i, i+1)
			msg = "宝石已返还"
		default:
			return fail(msgBadPayload)
		}
	}
	if w.persistBag(&next) != nil {
		return fail("保存失败，请重试")
	}
	*e = next
	return proto.GemResult{OK: true, Msg: msg}
}
