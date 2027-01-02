package game

import (
	"encoding/json"
	"fmt"
	"os"
	"sort"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

type gearScoreConfig struct {
	Dungeon, Raid, Couple                                        int
	Attack, Defense, HP, MP, Wing, Enhance, Excellent, Luck, Gem int
}

func (c *Content) loadGearScore(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var g gearScoreConfig
	if err := readYAML(path, &g); err != nil {
		return err
	}
	for _, n := range []int{g.Attack, g.Defense, g.HP, g.MP, g.Wing, g.Enhance, g.Excellent, g.Luck, g.Gem} {
		if n < 1 || n > 1000 {
			return fmt.Errorf("%s: gear score weights must be 1..1000", path)
		}
	}
	if min(g.Dungeon, g.Raid, g.Couple) < 0 {
		return fmt.Errorf("%s: negative dungeon recommendation", path)
	}
	c.GearScore = &g
	return nil
}

func (w *World) dungeonScore(e *Entity, s *proto.DungeonState) {
	g := w.content.GearScore
	if g == nil || e == nil {
		return
	}
	s.ScoreTarget = g.Dungeon
	if s.Raid {
		s.ScoreTarget = g.Raid
	} else if s.Couple {
		s.ScoreTarget = g.Couple
	}
	s.WornScore = 0
	for _, it := range e.Equip {
		s.WornScore += w.gearScore(it)
	}
}

// Intrinsic item value, independent of the wearer and set thresholds. Zero is reserved for non-gear.
func (w *World) gearScore(it Item) int {
	if slotEmpty(it) || w.content == nil || w.content.GearScore == nil {
		return 0
	}
	t, ok := w.itemTpl(it.TplID)
	if !ok || t.Type != "equip" || !validEquipSlot(t.Slot) {
		return 0
	}
	g := w.content.GearScore
	atk := t.Atk * g.Attack
	if t.AtkMin != 0 || t.AtkMax != 0 {
		atk = (t.AtkMin + t.AtkMax) * g.Attack / 2
	}
	score := atk + t.Matk*g.Attack + (t.Def+t.Mdef)*g.Defense + t.HP*g.HP + t.MP*g.MP + (t.DmgUp+t.Absorb)*g.Wing + it.Level*g.Enhance
	word := w.content.Runeword.match(it)
	score += 2*word.Attack*g.Attack + word.Defense*g.Defense
	flat := w.addBonus(it) + w.socketBonus(it)
	if t.Slot == "weapon" {
		score += flat * g.Attack
	} else {
		score += flat * g.Defense
	}
	if it.Luck {
		score += g.Luck
	}
	remaining := w.gemSlots(it)
	for _, code := range it.Exc {
		if validExc(t, code) {
			score += g.Excellent
		} else if remaining > 0 && w.gemID(code) > 0 {
			score += g.Gem
			remaining--
		}
	}
	return max(1, score)
}

func (w *World) sortGear(e *Entity) {
	bag := bagItems(e)
	rank := func(it Item) int {
		if slotEmpty(it) {
			return -1
		}
		return w.gearScore(it)
	}
	sort.SliceStable(bag, func(i, j int) bool { return rank(bag[i]) > rank(bag[j]) })
	e.dirty = true
}

// Select before swapping: displaced items never compete again. Strict > keeps
// worn pieces on ties and otherwise prefers the lowest original bag index.
func (w *World) equipBest(e *Entity) (int, bool) {
	best := make(map[string]int)
	for i, it := range bagItems(e) {
		score := w.gearScore(it)
		if score == 0 {
			continue
		}
		t := w.content.Items[it.TplID]
		if w.equipRestriction(e, t) != "" {
			continue
		}
		current := e.Equip[t.Slot]
		if j, ok := best[t.Slot]; ok {
			current = e.Inv[j]
		}
		if score > w.gearScore(current) {
			best[t.Slot] = i
		}
	}
	count, wings := 0, false
	for i, it := range bagItems(e) {
		t := w.content.Items[it.TplID]
		if j, ok := best[t.Slot]; !ok || j != i {
			continue
		}
		if ok, _, slot := w.tryEquip(e, i); ok {
			count++
			wings = wings || slot == "wings"
		}
	}
	if count > 0 {
		e.dirty = true
	}
	return count, wings
}

func (w *World) gearAction(e *Entity, action string) (proto.GearScoreResult, bool) {
	fail := func(s string) proto.GearScoreResult { return proto.GearScoreResult{Msg: s} }
	switch {
	case e == nil:
		return fail(msgNotInGame), false
	case e.Dead:
		return fail(msgDead), false
	case w.content == nil || w.content.GearScore == nil:
		return fail("装备评分未开放"), false
	case action == "sort":
		w.sortGear(e)
		return proto.GearScoreResult{OK: true, Msg: "已按评分降序整理"}, false
	case action == "best":
		n, wings := w.equipBest(e)
		if n == 0 {
			return fail("暂无可穿戴的更高评分装备"), false
		}
		return proto.GearScoreResult{OK: true, Msg: fmt.Sprintf("已换装 %d 件", n)}, wings
	default:
		return fail(msgBadPayload), false
	}
}

func (w *World) onGearScore(sess *net.Session, f proto.Frame) {
	var req proto.GearScoreReq
	if json.Unmarshal(f.Payload, &req) != nil {
		_ = sess.Send(proto.CmdS2CGearScore, f.Seq, proto.GearScoreResult{Msg: msgBadPayload})
		return
	}
	seq := f.Seq
	w.post(func(w *World) {
		e := w.playerBySession(sess.ID())
		if req.Action == "loot" {
			result := w.setLoot(e, req.Loot)
			_ = sess.Send(proto.CmdS2CGearScore, seq, result)
			if result.OK {
				w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
			}
			return
		}
		result, wings := w.gearAction(e, req.Action)
		_ = sess.Send(proto.CmdS2CGearScore, seq, result)
		if !result.OK {
			return
		}
		if req.Action == "sort" {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
			return
		}
		slot := ""
		if wings {
			slot = "wings"
		}
		w.afterGearChange(e, slot)
		w.advanceGuide(e, guideEquip)
	})
}
