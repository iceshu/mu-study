package game

import (
	"encoding/json"
	"fmt"
	"maps"
	"os"
	"strings"
	"unicode"
	"unicode/utf8"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type PresetConfig struct {
	NameLimit int `yaml:"name_limit"`
}

func (c *Content) loadPreset(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	if err := readYAML(path, &c.Preset); err != nil {
		return err
	}
	if c.Preset.NameLimit < 1 || c.Preset.NameLimit > 8 {
		return fmt.Errorf("%s: name_limit must be 1..8", path)
	}
	return nil
}

// Equipment has no instance IDs. Match all persisted properties, normalizing
// empty excellent lists as the inventory store does on reload.
func presetKey(it Item) string {
	if slotEmpty(it) {
		return ""
	}
	if len(it.Exc) == 0 {
		it.Exc = nil
	}
	b, _ := json.Marshal(it)
	return string(b)
}

func (w *World) wornPreset(e *Entity) store.GearPreset {
	var p store.GearPreset
	for i, slot := range gearSlots {
		it := e.Equip[slot]
		p.Keys[i] = presetKey(it)
		p.Score += w.gearScore(it)
	}
	return p
}

// Called on a staged entity. Exchange occupied slots first so any newly
// vacated bag cells are available for pieces that must come off entirely.
func (w *World) stagePreset(e *Entity, p store.GearPreset) string {
	e.Equip = maps.Clone(e.Equip)
	if e.Equip == nil {
		e.Equip = make(map[string]Item)
	}
	bag := bagItems(e)
	for i, slot := range gearSlots {
		key := p.Keys[i]
		if key == "" {
			continue
		}
		if presetKey(e.Equip[slot]) != key {
			found := -1
			for j, it := range bag {
				if presetKey(it) == key {
					found = j
					break
				}
			}
			if found < 0 {
				return "装备缺失或属性已变化，请检查背包"
			}
			bag[found], e.Equip[slot] = e.Equip[slot], bag[found]
		}
		it := e.Equip[slot]
		tpl, ok := w.itemTpl(it.TplID)
		if !ok || tpl.Type != "equip" || tpl.Slot != slot || it.Count != 1 {
			return "装备部位无效"
		}
		if w.equipRestriction(e, tpl) != "" {
			return "职业、等级或属性不满足穿戴要求"
		}
	}
	for i, slot := range gearSlots {
		if p.Keys[i] != "" || slotEmpty(e.Equip[slot]) {
			continue
		}
		j := firstEmpty(bag)
		if j < 0 {
			return msgBagFull
		}
		bag[j] = e.Equip[slot]
		delete(e.Equip, slot)
	}
	e.markGuide(guideWear)
	w.recompute(e, false)
	return ""
}

func (w *World) changePreset(e *Entity, q proto.PresetRequest) (bool, string) {
	limit := w.content.Preset.NameLimit
	if limit == 0 {
		return false, "装备预设暂未开放"
	}
	if q.Action == "info" {
		return true, ""
	}
	if q.Slot < 1 || q.Slot > len(e.ach.Presets) {
		return false, "预设编号无效"
	}
	if e.Dead {
		return false, "死亡时无法操作"
	}
	next := *e
	p := &next.ach.Presets[q.Slot-1]
	empty := [len(gearSlots)]string{}
	msg := ""
	switch q.Action {
	case "save":
		worn := w.wornPreset(e)
		if worn.Keys == empty {
			return false, "请先穿戴装备"
		}
		p.Keys, p.Score = worn.Keys, worn.Score
		msg = "已保存当前装备"
	case "rename":
		name := strings.TrimSpace(q.Name)
		if name == "" || utf8.RuneCountInString(name) > limit || strings.IndexFunc(name, func(r rune) bool { return !unicode.IsPrint(r) }) >= 0 {
			return false, fmt.Sprintf("名称须为 1 至 %d 个可显示字符", limit)
		}
		p.Name = name
		msg = "已更新名称"
	case "swap":
		if p.Keys == empty {
			return false, "请先保存预设"
		}
		if p.Keys == w.wornPreset(e).Keys {
			return false, "当前已穿戴此套装备"
		}
		if reason := w.stagePreset(&next, *p); reason != "" {
			return false, reason
		}
		msg = "已切换装备"
	default:
		return false, msgBadPayload
	}
	if err := w.persistBag(&next); err != nil {
		return false, "保存失败，请重试"
	}
	*e = next
	return true, msg
}

func (w *World) onPreset(s *net.Session, f proto.Frame) {
	var q proto.PresetRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		q = proto.PresetRequest{}
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil || w.content == nil {
			return
		}
		wings := presetKey(e.Equip["wings"])
		state := proto.PresetState{Limit: w.content.Preset.NameLimit}
		state.OK, state.Msg = w.changePreset(e, q)
		if state.OK && q.Action == "swap" {
			changed := ""
			if wings != presetKey(e.Equip["wings"]) {
				changed = "wings"
			}
			w.afterGearChange(e, changed)
			w.advanceGuide(e, guideEquip)
		}
		worn := w.wornPreset(e)
		for i, p := range e.ach.Presets {
			row := &state.Rows[i]
			row.Name = p.Name
			row.Score = p.Score
			for _, key := range p.Keys {
				if key != "" {
					row.Count++
				}
			}
			row.Active = row.Count > 0 && p.Keys == worn.Keys
		}
		w.send(e, proto.CmdS2CPreset, f.Seq, state)
	})
}
