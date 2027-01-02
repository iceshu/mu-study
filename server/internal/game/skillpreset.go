package game

import (
	"encoding/json"
	"fmt"
	"os"
	"slices"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type SkillPresetConfig struct {
	CombatSeconds int `yaml:"combat_seconds"`
}

func (c *Content) loadSkillPreset(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	if err := readYAML(path, &c.SkillPreset); err != nil {
		return err
	}
	if n := c.SkillPreset.CombatSeconds; n < 4 || n > 60 {
		return fmt.Errorf("%s: combat_seconds must be 4..60", path)
	}
	return nil
}

// Locked class skills keep their HUD placeholders. Reordering never grants a skill.
func (w *World) validBar(e *Entity, bar [4]int) bool {
	kit := w.content.Classes[e.Class].Skills
	if len(kit) == 0 || len(kit) > len(bar) {
		return false
	}
	for i, id := range bar {
		if id == 0 && i >= len(kit) {
			return !slices.ContainsFunc(bar[i:], func(v int) bool { return v != 0 })
		}
		sk, ok := w.content.Skills[id]
		// Only the original kit may occupy a slot while locked.
		if !ok || id <= 1 || (!slices.Contains(kit, id) && !hasLearnedSkill(e, id)) || slices.Contains(bar[:i], id) || !w.content.allowsClass(sk.Classes, e.Class) {
			return false
		}
	}
	return true
}

func (w *World) skillBar(e *Entity) [4]int {
	if w.content.SkillPreset.CombatSeconds > 0 && w.validBar(e, e.ach.SkillBar) {
		return e.ach.SkillBar
	}
	var bar [4]int
	copy(bar[:], w.content.Classes[e.Class].Skills)
	return bar
}

func captureSkills(e *Entity, bar [4]int) store.SkillPreset {
	p := store.SkillPreset{Bar: bar}
	for i, id := range bar {
		if id != 0 {
			p.Masks[i] = e.RuneMasks[id]
		}
	}
	return p
}

// Account for every released socket before checking availability. Never modify
// the live mask map or copy saved stock/levels/cooldowns back into the player.
func (w *World) stageSkills(e *Entity, p store.SkillPreset) string {
	if !w.validBar(e, p.Bar) {
		return "方案为空或职业技能已变更"
	}
	masks := copyIntMap(e.RuneMasks)
	if masks == nil {
		masks = map[int]int{}
	}
	stock := e.RuneStock
	for i, id := range p.Bar {
		mask := p.Masks[i]
		if mask != 0 && (mask&^fullSet != 0 || !runeSkill(w.content.Skills[id]) || !hasLearnedSkill(e, id)) {
			return "符文槽已失效，请重新保存"
		}
		if id == 0 {
			continue
		}
		for k := range stock {
			if masks[id]&(1<<k) != 0 {
				stock[k]++
			}
			if mask&(1<<k) != 0 {
				stock[k]--
			}
		}
		masks[id] = mask
	}
	for _, n := range stock {
		if n < 0 {
			return "符文不足，无法切换"
		}
	}
	e.RuneStock, e.RuneMasks, e.ach.SkillBar = stock, masks, p.Bar
	return ""
}

func (w *World) changeSkillPreset(e *Entity, q proto.SkillPresetRequest) (bool, string) {
	lock := w.content.SkillPreset.CombatSeconds
	if lock == 0 {
		return false, "技能栏预设未开放"
	}
	if q.Action == "info" {
		return true, ""
	}
	if q.Action != "apply" && (q.Slot < 1 || q.Slot > 3) {
		return false, msgBadPayload
	}
	if e.Dead || e.HP <= 0 || w.trades[e.ID] != nil {
		return false, "死亡或交易中无法操作"
	}
	next := *e
	msg := "已保存技能顺序与当前符文"
	if (q.Action == "swap" || q.Action == "apply") && time.Since(e.LastCombatAt) < time.Duration(lock)*time.Second {
		return false, fmt.Sprintf("脱离战斗 %d 秒后才能切换", lock)
	}
	switch q.Action {
	case "save", "apply":
		bar := w.skillBar(e)
		if q.Action == "apply" && q.Bar == nil {
			return false, msgBadPayload
		}
		if q.Bar != nil {
			if len(q.Bar) != len(bar) {
				return false, msgBadPayload
			}
			copy(bar[:], q.Bar)
		}
		if !w.validBar(e, bar) {
			return false, "技能顺序无效"
		}
		if q.Action == "apply" {
			next.ach.SkillBar = bar
			msg = "已应用技能顺序，符文与预设不变"
		} else {
			next.ach.SkillPresets[q.Slot-1] = captureSkills(e, bar)
		}
	case "swap":
		if reason := w.stageSkills(&next, next.ach.SkillPresets[q.Slot-1]); reason != "" {
			return false, reason
		}
		msg = "已切换技能栏与符文"
	default:
		return false, msgBadPayload
	}
	if w.persistBag(&next) != nil {
		return false, "保存失败，请重试"
	}
	*e = next
	return true, msg
}

func (w *World) onSkillPreset(s *net.Session, f proto.Frame) {
	var q proto.SkillPresetRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		q = proto.SkillPresetRequest{}
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil || w.content == nil {
			return
		}
		var v proto.SkillPresetState
		v.OK, v.Msg = w.changeSkillPreset(e, q)
		if w.content.SkillPreset.CombatSeconds == 0 {
			w.send(e, proto.CmdS2CSkillPreset, f.Seq, v)
			return
		}
		v.Bar = w.skillBar(e)
		current := captureSkills(e, v.Bar)
		for i, p := range e.ach.SkillPresets {
			v.Rows[i] = proto.SkillPresetRow{Bar: p.Bar, Masks: p.Masks, Active: p.Bar[0] != 0 && p == current}
		}
		if v.OK && (q.Action == "swap" || q.Action == "apply") {
			w.send(e, proto.CmdS2CSkillSync, 0, skillSyncOf(w, e))
		}
		if v.OK && q.Action == "swap" {
			runes := w.runeView(e)
			runes.OK = true
			w.send(e, proto.CmdS2CRuneResult, 0, runes)
		}
		w.send(e, proto.CmdS2CSkillPreset, f.Seq, v)
	})
}
