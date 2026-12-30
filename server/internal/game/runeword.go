package game

import (
	"encoding/json"
	"fmt"
	"maps"
	"os"
	"slices"
	"strings"
	"unicode/utf8"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

const wordPrefix = "word:"
const wordRunes = "炎岩风"

type wordRecipe struct {
	Name     string `json:"name"`
	Sequence string `json:"sequence"`
	Attack   int    `json:"attack"`
	Defense  int    `json:"defense"`
}
type wordConfig struct {
	Cost    int
	Recipes []wordRecipe
}

func validSequence(s string) bool {
	if n := utf8.RuneCountInString(s); n < 1 || n > 3 {
		return false
	}
	for _, r := range s {
		if !strings.ContainsRune(wordRunes, r) {
			return false
		}
	}
	return true
}

func (c *Content) loadRuneword(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg wordConfig
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if cfg.Cost < 1 || cfg.Cost > 999 || len(cfg.Recipes) < 1 || len(cfg.Recipes) > 3 || c.Items[essenceID].Type != "essence" {
		return fmt.Errorf("runeword.yaml: need essence, cost 1..999 and 1..3 recipes")
	}
	seen := map[string]bool{}
	for _, r := range cfg.Recipes {
		if !validSequence(r.Sequence) || utf8.RuneCountInString(r.Sequence) != 3 || seen[r.Sequence] || r.Name == "" || utf8.RuneCountInString(r.Name) > 4 || min(r.Attack, r.Defense) < 0 || max(r.Attack, r.Defense) > 100 || r.Attack+r.Defense == 0 {
			return fmt.Errorf("runeword.yaml: invalid or repeated recipe %+v", r)
		}
		seen[r.Sequence] = true
	}
	c.Runeword = cfg
	return nil
}

// One ordered code travels with the item, independent of gem sockets.
func wordSequence(it Item) string {
	for _, code := range it.Exc {
		if seq, ok := strings.CutPrefix(code, wordPrefix); ok {
			return seq
		}
	}
	return ""
}
func (cfg wordConfig) match(it Item) wordRecipe {
	seq := wordSequence(it)
	for _, r := range cfg.Recipes {
		if seq == r.Sequence {
			return r
		}
	}
	return wordRecipe{}
}

type wordRequest struct {
	Action, Slot, Token, Rune string
	Cost                      int
}

func (w *World) wordView(e *Entity, msg string) map[string]any {
	cfg := w.content.Runeword
	if cfg.Cost == 0 {
		return map[string]any{"msg": "符文之语暂未开放"}
	}
	balance := 0
	for _, it := range bagItems(e) {
		if it.TplID == essenceID && it.Count > 0 {
			balance += it.Count
		}
	}
	rows := []map[string]any{}
	for _, slot := range gearSlots {
		it := e.Equip[slot]
		tpl := w.content.Items[it.TplID]
		if tpl.Type != "equip" || tpl.Slot != slot || slot == "wings" {
			continue
		}
		rows = append(rows, map[string]any{"slot": slot, "name": tpl.Name, "level": it.Level, "sequence": wordSequence(it), "token": presetKey(it), "active": cfg.match(it).Name})
	}
	return map[string]any{"gear": rows, "balance": balance, "cost": cfg.Cost, "recipes": cfg.Recipes, "runes": wordRunes, "msg": msg}
}

func (w *World) inscribe(e *Entity, q wordRequest) string {
	cfg := w.content.Runeword
	if cfg.Cost == 0 || e.Dead || w.instance || w.trades[e.ID] != nil {
		return "当前无法刻印"
	}
	it := e.Equip[q.Slot]
	tpl := w.content.Items[it.TplID]
	if !validEquipSlot(q.Slot) || q.Slot == "wings" || tpl.Type != "equip" || tpl.Slot != q.Slot || q.Token != presetKey(it) {
		return "装备已变化，请重新选择"
	}
	next := *e
	seq := wordSequence(it)
	msg := "已移除末枚符文"
	switch q.Action {
	case "socket":
		if q.Cost != cfg.Cost || utf8.RuneCountInString(q.Rune) != 1 || !validSequence(seq+q.Rune) {
			return "符文或消耗无效，请刷新"
		}
		if !spendEssence(&next, cfg.Cost) {
			return "装备精华不足"
		}
		seq += q.Rune
		msg = "刻印成功"
	case "remove":
		if !validSequence(seq) {
			return "没有可移除的符文"
		}
		_, n := utf8.DecodeLastRuneInString(seq)
		seq = seq[:len(seq)-n]
	default:
		return msgBadPayload
	}
	it.Exc = slices.DeleteFunc(slices.Clone(it.Exc), func(s string) bool { return strings.HasPrefix(s, wordPrefix) })
	if seq != "" {
		it.Exc = append(it.Exc, wordPrefix+seq)
	}
	next.Equip = maps.Clone(e.Equip)
	next.Equip[q.Slot] = it
	w.recompute(&next, false)
	if w.persistBag(&next) != nil {
		return "保存失败，请重试"
	}
	*e = next
	w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
	return msg
}

func (w *World) onRuneword(s *net.Session, f proto.Frame) {
	var q wordRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		if e := w.playerOf(s); e != nil && w.content != nil {
			msg := ""
			if q.Action != "info" {
				msg = w.inscribe(e, q)
			}
			w.send(e, proto.CmdS2CRuneword, f.Seq, w.wordView(e, msg))
		}
	})
}
