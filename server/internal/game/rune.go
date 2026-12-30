package game

import (
	"encoding/json"
	"fmt"
	"slices"
	"sort"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

// Wire and save order is stable. Each skill has one socket per kind.
var runeKinds = []string{"damage", "cooldown", "mana", "crit"}
var runeNames = []string{"强攻", "迅捷", "凝神", "会心"}

const (
	damageSocket = 1 << iota
	cooldownSocket
	manaSocket
	critSocket
	fullSet = damageSocket | cooldownSocket | manaSocket | critSocket
)

type RuneRules struct{ Drop, Cost, Damage, Cooldown, Mana, Crit, Set int }

func (c *Content) loadRune(path string) error {
	r := &c.Rune
	if err := readYAML(path, r); err != nil {
		return err
	}
	if r.Drop < 0 || r.Drop > 1000 || r.Cost < 1 || r.Cost > bagSize*stackMax || r.Damage < 1 || r.Damage > 100 || r.Cooldown < 1 || r.Cooldown > 50 || r.Mana < 1 || r.Mana > 90 || r.Crit < 1 || r.Crit > 100 || r.Set < 1 || r.Set > 100 {
		return fmt.Errorf("invalid rune rules: %s", path)
	}
	return nil
}

func runeSkill(s SkillTpl) bool { return s.ID > 1 && (s.Kind == "phys" || s.Kind == "magic") }

func (r RuneRules) apply(e *Entity, s SkillTpl) SkillTpl {
	if e == nil || !runeSkill(s) {
		return s
	}
	mask := e.RuneMasks[s.ID]
	if mask&damageSocket != 0 {
		bonus := r.Damage
		if mask == fullSet {
			bonus += r.Set
		}
		s.Mult *= float64(100+bonus) / 100
	}
	if mask&manaSocket != 0 && s.MP > 0 {
		s.MP = max(1, s.MP*(100-r.Mana)/100)
	}
	if mask&cooldownSocket != 0 && s.CDMs > 0 {
		s.CDMs = max(1, s.CDMs*(100-r.Cooldown)/100)
	}
	return s
}

func (w *World) runeView(e *Entity) proto.RuneResult {
	r := w.content.Rune
	v := proto.RuneResult{Cost: r.Cost, Set: r.Set, Effects: [4]int{r.Damage, r.Cooldown, r.Mana, r.Crit}, Stock: e.RuneStock, Skills: []proto.RuneSkill{}}
	for _, it := range bagItems(e) {
		if it.TplID == essenceID && it.Count > 0 {
			v.Balance += it.Count
		}
	}
	for id, s := range w.content.Skills {
		if runeSkill(s) && w.content.allowsClass(s.Classes, e.Class) {
			v.Skills = append(v.Skills, proto.RuneSkill{ID: id, Name: s.Name, Learned: hasLearnedSkill(e, id), Mask: e.RuneMasks[id]})
		}
	}
	sort.Slice(v.Skills, func(i, j int) bool { return v.Skills[i].ID < v.Skills[j].ID })
	return v
}

func (w *World) tryRune(e *Entity, q proto.RuneReq) proto.RuneResult {
	if e == nil || e.Kind != "player" {
		return proto.RuneResult{Msg: msgNotInGame}
	}
	v := w.runeView(e)
	fail := func(msg string) proto.RuneResult { v.Msg = msg; return v }
	if q.Action == "view" {
		v.OK = true
		return v
	}
	if e.Dead || w.trades[e.ID] != nil {
		return fail("死亡或交易中无法操作")
	}
	i := slices.Index(runeKinds, q.Kind)
	if i < 0 {
		return fail(msgBadPayload)
	}
	next := *e
	var msg string
	switch q.Action {
	case "buy":
		if !spendEssence(&next, v.Cost) {
			return fail("装备精华不足")
		}
		next.RuneStock[i]++
		msg = "兑换成功"
	case "equip", "unequip":
		s := w.content.Skills[q.Skill]
		if !runeSkill(s) || !w.content.allowsClass(s.Classes, e.Class) || !hasLearnedSkill(e, q.Skill) {
			return fail("请选择已学习的本职业攻击技能")
		}
		mask, bit := e.RuneMasks[q.Skill], 1<<i
		if q.Action == "equip" {
			if mask&bit != 0 || next.RuneStock[i] <= 0 {
				return fail("已镶嵌或符文不足")
			}
			mask |= bit
			next.RuneStock[i]--
			msg = "镶嵌成功"
		} else {
			if mask&bit == 0 {
				return fail("该槽为空")
			}
			mask &^= bit
			next.RuneStock[i]++
			msg = "已卸下"
		}
		next.RuneMasks = copyIntMap(e.RuneMasks)
		if next.RuneMasks == nil {
			next.RuneMasks = map[int]int{}
		}
		next.RuneMasks[q.Skill] = mask
	default:
		return fail(msgBadPayload)
	}
	if w.persistBag(&next) != nil {
		return fail("保存失败，请重试")
	}
	*e = next
	v = w.runeView(e)
	v.OK = true
	v.Msg = msg
	return v
}

func (w *World) dropRune(e *Entity) {
	if e.Dead || w.content.Rune.Drop <= 0 || w.rollIntn(1000) >= w.content.Rune.Drop {
		return
	}
	i := w.rollIntn(len(runeKinds))
	e.RuneStock[i]++
	e.dirty = true
	v := w.runeView(e)
	v.OK = true
	v.Msg = "获得" + runeNames[i] + "符文 ×1"
	w.send(e, proto.CmdS2CRuneResult, 0, v)
}

func (w *World) onRune(sess *net.Session, f proto.Frame) {
	var q proto.RuneReq
	if json.Unmarshal(f.Payload, &q) != nil {
		_ = sess.Send(proto.CmdS2CRuneResult, f.Seq, proto.RuneResult{Msg: msgBadPayload})
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(sess)
		v := w.tryRune(e, q)
		_ = sess.Send(proto.CmdS2CRuneResult, f.Seq, v)
		if v.OK && q.Action == "buy" {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
		if v.OK && (q.Action == "equip" || q.Action == "unequip") {
			w.send(e, proto.CmdS2CSkillSync, 0, skillSyncOf(w, e))
		}
	})
}
