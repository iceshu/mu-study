package game

import (
	"encoding/json"
	"fmt"
	"math"
	"os"
	"sort"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

type marketRule struct{ Lot, Step, Limits int }
type economyConfig struct {
	Markets map[int]marketRule
	NPC     int
	Recipes []proto.Conversion
}

func (c *Content) loadEconomy(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg economyConfig
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	for id, r := range cfg.Markets {
		base := c.Items[id].Price / 2
		if id <= 0 || base < 1 || r.Lot < 1 || r.Lot > 10000 || r.Step < 1 || r.Step > 25 || r.Limits < 1 || r.Limits > 25/r.Step {
			return fmt.Errorf("economy: invalid market %d", id)
		}
		listed := false
		for _, s := range c.Shops {
			if v, ok := shopOffer(s, id); ok {
				listed = true
				// Even a saturated reversal must not permit buying low and selling high for profit.
				if adjustedPrice(v.Price, -r.Step*r.Limits) <= adjustedPrice(base, r.Step*r.Limits) {
					return fmt.Errorf("economy: unsafe spread %d", id)
				}
			}
		}
		if !listed {
			return fmt.Errorf("economy: unlisted %d", id)
		}
	}
	if len(cfg.Recipes) > 32 || len(cfg.Recipes) > 0 && c.NPCs[cfg.NPC].ID == 0 {
		return fmt.Errorf("economy: invalid conversion NPC or recipe list")
	}
	seen := map[int]bool{}
	for _, v := range cfg.Recipes {
		if v.ID < 1 || seen[v.ID] || v.Input == v.Output || !stacks(c.Items[v.Input]) || !stacks(c.Items[v.Output]) || v.Need < 1 || v.Need > stackMax || v.Yield < 1 || v.Yield > stackMax {
			return fmt.Errorf("economy: invalid conversion %d", v.ID)
		}
		seen[v.ID] = true
	}
	c.Economy = cfg
	return nil
}

func adjustedPrice(base, pct int) int {
	if base <= 0 || base > math.MaxInt/125 || pct < -25 || pct > 25 {
		return 0
	}
	return max(1, base*(100+pct)/100)
}
func (w *World) shopQuote(id, base int) proto.ShopQuote {
	pct := 0
	if r, ok := w.content.Economy.Markets[id]; ok {
		pct = w.pressure[id] / r.Lot * r.Step
	}
	return proto.ShopQuote{TplID: id, Base: base, Buy: adjustedPrice(base, pct), Sell: adjustedPrice(w.content.Items[id].Price/2, pct)}
}
func (w *World) shopQuotes(shop int) []proto.ShopQuote {
	s := w.content.Shops[shop]
	var quotes []proto.ShopQuote
	for _, v := range s.Items {
		quotes = append(quotes, w.shopQuote(v.TplID, v.Price))
	}
	for id := range w.content.Economy.Markets {
		if _, ok := shopOffer(s, id); !ok {
			quotes = append(quotes, w.shopQuote(id, 0))
		}
	}
	sort.Slice(quotes, func(i, j int) bool { return quotes[i].TplID < quotes[j].TplID })
	return quotes
}
func (w *World) movePrice(id, delta int) int {
	r, ok := w.content.Economy.Markets[id]
	if !ok {
		return 0
	}
	if w.pressure == nil {
		w.pressure = make(map[int]int)
	}
	before, limit := w.pressure[id], r.Limits*r.Lot
	w.pressure[id] = max(-limit, min(limit, before+delta))
	return w.pressure[id] - before
}

func (w *World) onConvertMaterial(s *net.Session, f proto.Frame) {
	var q proto.ConvertMaterialReq
	if json.Unmarshal(f.Payload, &q) != nil {
		_ = s.Send(proto.CmdS2CConvertMaterial, f.Seq, proto.ConvertMaterialResult{Msg: msgBadPayload})
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		res := w.convertMaterial(e, q)
		_ = s.Send(proto.CmdS2CConvertMaterial, f.Seq, res)
		if res.OK {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
	})
}

func (w *World) convertMaterial(e *Entity, q proto.ConvertMaterialReq) proto.ConvertMaterialResult {
	fail := func(msg string) proto.ConvertMaterialResult { return proto.ConvertMaterialResult{Msg: msg} }
	if e == nil || w.content == nil {
		return fail(msgNotInGame)
	}
	if e.Dead || w.instance || w.trades[e.ID] != nil || petrified(e, time.Now()) {
		return fail("当前状态无法转换")
	}
	cfg := w.content.Economy
	npc, tpl, ok := w.findNPC(q.NpcID)
	if !ok || tpl.ID != cfg.NPC || q.NpcID != cfg.NPC {
		return fail("转换师不存在")
	}
	if chebyshevXY(e.X, e.Y, npc.X, npc.Y) > talkRange {
		return fail("请靠近转换师")
	}
	if q.Count < 1 || q.Count > 99 {
		return fail("一次可转换 1–99 组")
	}
	for _, v := range cfg.Recipes {
		if v.ID != q.ID {
			continue
		}
		// Config bounds both quantities by stackMax before multiplication. Inv is a value array.
		left, out := q.Count*v.Need, q.Count*v.Yield
		next := *e
		slots := bagItems(&next)
		for i, it := range slots {
			if it.TplID != v.Input || it.Count <= 0 {
				continue
			}
			take := min(left, it.Count)
			slots[i].Count -= take
			if slots[i].Count == 0 {
				slots[i] = Item{}
			}
			left -= take
			if left == 0 {
				break
			}
		}
		if left != 0 {
			return fail("材料不足")
		}
		if !w.addItem(&next, Item{TplID: v.Output, Count: out}) {
			return fail("背包空间不足")
		}
		if w.persistBag(&next) != nil {
			return fail("保存失败，请重试")
		}
		*e = next
		return proto.ConvertMaterialResult{OK: true, Msg: fmt.Sprintf("转换成功 · %s ×%d", w.content.Items[v.Output].Name, out), Output: v.Output, Count: out}
	}
	return fail("无效配方")
}
