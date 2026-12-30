package game

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

type starTier struct {
	Cost int `json:"cost"`
	HP   int `json:"hp"`
	Def  int `json:"def"`
}
type gearCodexConfig struct {
	Tiers []starTier `yaml:"tiers"`
}

func (c *gearCodexConfig) load(dir string) error {
	path := filepath.Join(dir, "gearcodex.yaml")
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	if err := readYAML(path, c); err != nil {
		return err
	}
	if len(c.Tiers) < 1 || len(c.Tiers) > 5 {
		return fmt.Errorf("gearcodex: expected 1-5 tiers")
	}
	var last starTier
	for i, t := range c.Tiers {
		if t.Cost < 1 || t.Cost >= bagSize || t.HP < last.HP || t.HP > 10 || t.Def < last.Def || t.Def > 2 || t.HP+t.Def == last.HP+last.Def {
			return fmt.Errorf("gearcodex: invalid tier %d", i+1)
		}
		last = t
	}
	return nil
}
func (w *World) starGear(id int) bool {
	t, ok := w.itemTpl(id)
	return ok && t.Type == "equip" && validEquipSlot(t.Slot)
}
func (w *World) starBonus(e *Entity) (sum starTier) {
	if w.catalog() == nil {
		return
	}
	tiers := w.content.Codex.gear.Tiers
	for id, n := range e.codex.Stars {
		if n > 0 && n <= len(tiers) && w.starGear(id) {
			sum.HP += tiers[n-1].HP
			sum.Def += tiers[n-1].Def
		}
	}
	return
}

// Keep one original: worn or modified pieces already serve as the original.
// Only unmodified bag duplicates can ever be consumed.
func spareGear(e *Entity, id int) []int {
	kept := false
	for _, it := range e.Equip {
		if it.TplID == id {
			kept = true
		}
	}
	var slots []int
	for i, it := range bagItems(e) {
		if it.TplID != id || it.Count != 1 {
			continue
		}
		if it.Level != 0 || it.Luck || len(it.Exc) != 0 || it.Reforge != nil {
			kept = true
			continue
		}
		slots = append(slots, i)
	}
	if !kept && len(slots) > 0 {
		slots = slots[1:]
	}
	return slots
}
func (w *World) feedGear(e *Entity, id, target int) (bool, string) {
	if e.Dead {
		return false, "死亡时无法升星"
	}
	tiers := w.content.Codex.gear.Tiers
	if !w.starGear(id) || target < 1 || target > len(tiers) || e.codex.Stars[id] != target-1 {
		return false, "装备或星级已变化"
	}
	cost := tiers[target-1].Cost
	slots := spareGear(e, id)
	if len(slots) < cost {
		return false, "普通重复装备不足"
	}
	next := *e
	next.codex = e.codex.Snapshot()
	if next.codex.Stars == nil {
		next.codex.Stars = make(map[int]int)
	}
	next.codex.Stars[id] = target
	next.collectItem(id)
	for _, i := range slots[len(slots)-cost:] {
		next.Inv[i] = Item{}
	}
	w.recompute(&next, false)
	if err := w.persistBag(&next); err != nil {
		return false, "保存失败，请重试"
	}
	*e = next
	return true, "装备图鉴升星成功"
}
func (w *World) gearCodexState(e *Entity) map[string]any {
	cfg := &w.content.Codex
	if len(cfg.gear.Tiers) == 0 {
		return nil
	}
	rows := []map[string]any{}
	for _, r := range cfg.entries[1] {
		if !w.starGear(r.ID) {
			continue
		}
		rows = append(rows, map[string]any{"id": r.ID, "name": r.Name, "count": e.codex.Stars[r.ID], "spare": len(spareGear(e, r.ID))})
	}
	sum := w.starBonus(e)
	return map[string]any{"rows": rows, "tiers": cfg.gear.Tiers, "hp": sum.HP, "def": sum.Def}
}
func (w *World) onGearCodex(s *net.Session, f proto.Frame) {
	var req struct{ ID, Target int }
	err := json.Unmarshal(f.Payload, &req)
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil || w.content == nil || w.content.Codex.Size == 0 {
			return
		}
		ok, msg := false, "无效升星请求"
		if err == nil {
			ok, msg = w.feedGear(e, req.ID, req.Target)
		}
		if ok {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
			w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
		}
		state := w.codexState(e)
		state["msg"] = msg
		w.send(e, proto.CmdS2CCodex, f.Seq, state)
	})
}
