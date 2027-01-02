package game

import (
	"encoding/json"
	"math"
	"math/rand"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

const (
	playerBaseLevel    = 1
	freePointsPerLevel = 5

	hpRegenPerSec = 1.0
	mpRegenPerSec = 2.0

	leashTiles         = 12
	monsterAttackEvery = 1500 * time.Millisecond
	dropLifetime       = 60 * time.Second
	playerReviveDelay  = 3 * time.Second
	pickupRange        = 2

	msgOK            = "ok"
	msgNotInGame     = "not in game"
	msgDead          = "dead"
	msgUnknownSkill  = "unknown skill"
	msgInvalidTarget = "invalid target"
	msgOutOfRange    = "out of range"
	msgNotEnoughMP   = "not enough mp"
	msgSkillCooling  = "skill cooling"
	msgNotFound      = "not found"
	msgTooFar        = "too far"
	msgNoItem        = "no such item"
	msgBadPayload    = "bad payload"

	skillLevelMax = 3
	talkRange     = 3
)

// computeDamage is dmg = max(1, round(atk*mult) - def + roll).
// roll is inclusive in 0..atk/4. atk 0 therefore always deals 1.
// r may be nil, in which case the global math/rand source is used.
func computeDamage(atk int, mult float64, def int, r *rand.Rand) int {
	return applyDamageFormula(atk, mult, def, rollVariance(atk, r))
}

// applyDamageFormula applies an already-rolled variance term.
func applyDamageFormula(atk int, mult float64, def int, roll int) int {
	base := int(math.Round(float64(atk) * mult))
	dmg := base - def + roll
	if dmg < 1 {
		return 1
	}
	return dmg
}

func rollVariance(atk int, r *rand.Rand) int {
	spread := atk / 4
	if spread <= 0 {
		return 0
	}
	if r != nil {
		return r.Intn(spread + 1)
	}
	return rand.Intn(spread + 1)
}

func initPlayer(e *Entity) {
	if e == nil {
		return
	}
	e.Kind = "player"
	e.Class = classWarrior
	e.Level = playerBaseLevel
	e.Exp = 0
	e.Gold = 0
	e.Inv = [bagSize]Item{}
	e.Equip = make(map[string]Item)
	e.SpawnIdx = -1
	e.SkillCD = make(map[int]time.Time)
	e.SkillLevel = map[int]int{}
	e.SkillExp = map[int]int{}
	e.Quests = map[int]*QuestState{}
	e.Dead = false
	applyClassBase(nil, e)
	applyNaked(nil, e, true)
}

// applyNaked writes the attribute curve with no gear. recompute adds equipment.
func applyNaked(c *Content, e *Entity, fill bool) {
	if e == nil {
		return
	}
	if statsUnset(e) {
		applyClassBase(c, e)
	}
	hp, mp, dmgMin, dmgMax, def, matk, mdef := nakedStats(c, e)
	if hp < 1 {
		hp = 1
	}
	e.MaxHP, e.MaxMP = hp, mp
	e.DmgMin, e.Atk, e.Def, e.Matk, e.Mdef = dmgMin, dmgMax, def, matk, mdef
	if fill {
		e.HP, e.MP = hp, mp
	}
}

// physicalDamage rolls inclusive [dmgMin, atk] and then subtracts defense.
// Units without a minimum stay on computeDamage, which rolls 0..atk/4.
func physicalDamage(dmgMin, atk int, mult float64, def int, r *rand.Rand) int {
	if dmgMin < 1 {
		dmgMin = 1
	}
	if atk < dmgMin {
		atk = dmgMin
	}
	rolled := dmgMin
	spread := atk - dmgMin
	if spread > 0 {
		if r != nil {
			rolled += r.Intn(spread + 1)
		} else {
			rolled += rand.Intn(spread + 1)
		}
	}
	return applyDamageFormula(rolled, mult, def, 0)
}

func (w *World) onAttack(sess *net.Session, f proto.Frame) {
	var req proto.AttackReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CAttackResult, f.Seq, proto.AttackResult{OK: false, Msg: msgBadPayload})
		return
	}
	seq, targetID, skillID := f.Seq, req.TargetID, req.SkillID
	w.post(func(w *World) { w.handleAttack(sess, seq, targetID, skillID, req.Direction) })
}

func (w *World) onPickUp(sess *net.Session, f proto.Frame) {
	var req proto.PickUpReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CPickUpResult, f.Seq, proto.PickUpResult{OK: false, Msg: msgBadPayload})
		return
	}
	seq, dropID := f.Seq, req.DropID
	w.post(func(w *World) { w.handlePickUp(sess, seq, dropID, req.Auto) })
}

func (w *World) onUseItem(sess *net.Session, f proto.Frame) {
	var req proto.UseItemReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CPickUpResult, f.Seq, proto.PickUpResult{OK: false, Msg: msgBadPayload})
		return
	}
	seq, tplID := f.Seq, req.TplID
	w.post(func(w *World) { w.handleUseItem(sess, seq, tplID) })
}

func (w *World) handleAttack(sess *net.Session, seq uint32, targetID int64, skillID int, direction *proto.Point) {
	if sess == nil {
		return
	}
	id, ok := w.bySession[sess.ID()]
	e := w.entities[id]
	if !ok || e == nil {
		_ = sess.Send(proto.CmdS2CAttackResult, seq, proto.AttackResult{OK: false, Msg: msgNotInGame})
		return
	}
	accepted, msg, crit, miss := w.tryAttack(e, targetID, skillID, time.Now(), direction)
	_ = sess.Send(proto.CmdS2CAttackResult, seq, proto.AttackResult{OK: accepted, Msg: msg, Crit: crit, Miss: miss})
	_ = sess.Send(proto.CmdS2CSkillSync, seq, skillSyncOf(w, e))
	if accepted {
		w.advanceGuide(e, guideActionForSkill(skillID))
	}
}

// tryAttack validates a client swing and, on success, spends mp and cooldown
// before resolving hits. Callers send 1025; this function sends 1016/1017/...
// kind buff ignores the target and shields the caster. kind heal may target the
// caster or another living player inside range. phys/magic/dot reject npcs.
// AOE needs one legal target, then also hits monsters and legal PvP targets
// around the caster (melee) or the primary target (ranged).
func (w *World) tryAttack(e *Entity, targetID int64, skillID int, now time.Time, direction ...*proto.Point) (ok bool, msg string, crit bool, miss bool) {
	if e == nil {
		return false, msgNotInGame, false, false
	}
	w.stopFollow(e, "进入战斗，停止跟随")
	if petrified(e, now) {
		return false, "", false, false
	}
	if e.Dead || e.HP <= 0 {
		return false, msgDead, false, false
	}
	if w.content == nil {
		return false, msgUnknownSkill, false, false
	}
	skill, ok := w.content.Skills[skillID]
	if !ok {
		return false, msgUnknownSkill, false, false
	}
	if skill.Kind == "" {
		skill.Kind = "phys"
	}
	if !w.catalog().allowsClass(skill.Classes, e.Class) {
		return false, msgClassMismatch, false, false
	}
	if !hasLearnedSkill(e, skill.ID) {
		return false, msgSkillNotLearned, false, false
	}
	if skill.Ultimate && e.Level < skill.ReqLevel {
		return false, msgLevelTooLow, false, false
	}
	skill = w.castSkill(e, skill)
	if skill.Kind == "dash" {
		var dir *proto.Point
		if len(direction) > 0 {
			dir = direction[0]
		}
		ok, msg := w.tryDash(e, skill, dir, now)
		if ok {
			practiceSkill(e, skill.ID)
		}
		return ok, msg, false, false
	}
	var target *Entity
	switch skill.Kind {
	case "buff":
	case "heal":
		var msg string
		target, msg = w.healTarget(e, targetID, skill)
		if msg != "" {
			return false, msg, false, false
		}
	default:
		var msg string
		target, msg = w.attackTarget(e, targetID, skill)
		if msg != "" {
			return false, msg, false, false
		}
	}
	if e.MP < skill.MP {
		return false, msgNotEnoughMP, false, false
	}
	if e.SkillCD == nil {
		e.SkillCD = make(map[int]time.Time)
	}
	if now.Before(w.skillReady(e, skill)) {
		return false, msgSkillCooling, false, false
	}
	e.MP -= skill.MP
	e.SkillCD[skill.ID] = now
	if skill.Ultimate {
		e.ultimateReady = now.Add(w.effectiveSkillCD(e, skill))
	}
	if skill.Kind != "heal" && skill.Kind != "buff" {
		e.LastCombatAt = now
	}
	mult := effectiveMult(skill.Mult, skillLevel(e, skill.ID))
	if skill.Kind == "magic" || skill.Kind == "phys" {
		mult = w.content.Farm.foodMultiplier(e, now, mult)
		mult = w.content.Housing.restMultiplier(e, now, mult)
	}
	switch skill.Kind {
	case "buff":
		e.ShieldPct = skill.ShieldPct
		e.ShieldSkill = skill.ID
		e.ShieldUntil = now.Add(time.Duration(skill.DurationMs) * time.Millisecond)
		// AOI is event-driven (enter/leave/revive only), so the caster learns
		// the authoritative remaining time from an AttrSync pushed right here.
		w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncAt(e, now))
	case "heal":
		w.applyHeal(e, target, skill.ID, healAmount(e.Matk, mult, skill.HealFlat))
	case "dot":
		w.applyPoison(e, target, skill, mult, now)
	case "magic", "phys":
		if skill.AOE {
			crit, miss = w.splash(e, target, skill, mult, now)
		} else {
			crit, miss = w.strike(e, target, skill, mult, now)
		}
	default:
		crit, miss = w.strike(e, target, skill, mult, now)
	}
	practiceSkill(e, skill.ID)
	w.gainSkillExp(e, skill.ID)
	if skill.Ultimate {
		w.savePlayer(e)
	}
	return true, msgOK, crit, miss
}

func (w *World) effectiveSkillCD(e *Entity, skill SkillTpl) time.Duration {
	baseMs := skill.CDMs
	if baseMs <= 0 || skill.ID != 0 || e == nil || !e.characterStats() {
		return time.Duration(baseMs) * time.Millisecond
	}
	weaponSpeed := 0
	if w != nil {
		if wp, ok := e.Equip["weapon"]; ok {
			if tpl, exists := w.itemTpl(wp.TplID); exists && tpl.Speed > 0 {
				weaponSpeed = tpl.Speed
			}
		}
	}
	agiBonus := max(0, e.Agi-25)
	reduceMs := min(250, weaponSpeed*5+agiBonus*2)
	return time.Duration(max(350, baseMs-reduceMs)) * time.Millisecond
}

func (w *World) rootClassOf(class int) int {
	if w != nil && w.content != nil {
		return w.content.rootClass(class)
	}
	switch class {
	case 4:
		return classWarrior
	case 5:
		return classMage
	case 6:
		return classTaoist
	case 8:
		return 7
	default:
		return class
	}
}

func (w *World) effectiveSkillRange(e *Entity, skill SkillTpl) int {
	if skill.ID != 0 || e == nil || !e.characterStats() {
		return skill.Range
	}
	switch w.rootClassOf(e.Class) {
	case classMage, classTaoist:
		return max(skill.Range, 5)
	default:
		return skill.Range
	}
}

func (w *World) attackTarget(e *Entity, targetID int64, skill SkillTpl) (*Entity, string) {
	target := w.entities[targetID]
	if target == nil || target.Dead || target.HP <= 0 || target.ID == e.ID || target.Kind == "npc" || target.Invulnerable {
		return nil, msgInvalidTarget
	}
	if !w.inView(e.X, e.Y, target.ID) {
		return nil, msgInvalidTarget
	}
	if target.Kind == "player" {
		if msg := w.pvpBlock(e, target, time.Now()); msg != "" {
			return nil, msg
		}
	}
	if chebyshevXY(e.X, e.Y, target.X, target.Y) > w.effectiveSkillRange(e, skill) {
		return nil, msgOutOfRange
	}
	return target, ""
}

func (w *World) healTarget(e *Entity, targetID int64, skill SkillTpl) (*Entity, string) {
	if targetID == e.ID {
		return e, ""
	}
	target := w.entities[targetID]
	if target == nil || target.Dead || target.HP <= 0 || target.Kind != "player" {
		return nil, msgInvalidTarget
	}
	if !w.inView(e.X, e.Y, target.ID) {
		return nil, msgInvalidTarget
	}
	if chebyshevXY(e.X, e.Y, target.X, target.Y) > skill.Range {
		return nil, msgOutOfRange
	}
	return target, ""
}

func (w *World) strike(attacker, target *Entity, skill SkillTpl, mult float64, now time.Time) (crit, miss bool) {
	if attacker == nil || target == nil {
		return false, false
	}
	if !w.rollHit(attacker, target) {
		w.broadcastDamage(attacker, target, skill.ID, 0, false, false, true)
		return false, true
	}
	extraCrit := 0
	if runeSkill(skill) && attacker.RuneMasks[skill.ID]&critSocket != 0 {
		extraCrit = w.content.Rune.Crit
	}
	crit = w.rollCritBonus(attacker, extraCrit)
	var amount int
	isMagic := skill.Kind == "magic" || (skill.ID == 0 && attacker.characterStats() && w.rootClassOf(attacker.Class) == classMage)
	if isMagic {
		amount = magicDamage(attacker.Matk, mult, target.Mdef)
		if crit {
			amount = max(amount+1, amount*135/100)
		}
	} else if crit {
		if attacker.DmgMin > 0 {
			amount = critPhysicalAmount(attacker.DmgMin, attacker.Atk, mult, target.Def)
		} else {
			amount = critLegacyAmount(attacker.Atk, mult, target.Def)
		}
	} else if attacker.DmgMin > 0 {
		amount = physicalDamage(attacker.DmgMin, attacker.Atk, mult, target.Def, nil)
	} else {
		amount = computeDamage(attacker.Atk, mult, target.Def, nil)
	}
	amount = w.weatherStrike(attacker, target, isMagic, amount, now)
	// Gear on the attacker: wings raise every hit, excDmg rolls 卓越一击.
	amount = amount * (100 + attacker.Gear.DmgUp) / 100
	exc := attacker.Gear.ExcRate > 0 && w.rollIntn(100) < attacker.Gear.ExcRate
	if exc {
		amount = amount * 3 / 2
	}
	amount += w.mercAssist(attacker, target, now)
	w.resolveDamage(attacker, target, skill.ID, amount, now, exc, crit, true)
	return crit, false
}

func (w *World) splash(e, target *Entity, skill SkillTpl, mult float64, now time.Time) (crit, miss bool) {
	// The primary target was validated by attackTarget. Include it exactly once,
	// independently of the secondary-target radius scan.
	center := target
	if skill.Range <= 2 {
		center = e
	}
	hits := []*Entity{target}
	for _, other := range w.entities {
		if other == nil || other.ID == e.ID || other.ID == target.ID || other.Dead || other.HP <= 0 || other.Invulnerable {
			continue
		}
		if other.Kind != "monster" && other.Kind != "player" {
			continue
		}
		if chebyshevXY(center.X, center.Y, other.X, other.Y) > skill.AOERadius {
			continue
		}
		if other.Kind == "player" && w.pvpBlock(e, other, now) != "" {
			continue
		}
		hits = append(hits, other)
	}
	for i, tgt := range hits {
		c, m := w.strike(e, tgt, skill, mult, now)
		if i == 0 {
			crit, miss = c, m
		}
	}
	return crit, miss
}

// applyHeal restores HP. The 1016 that follows uses amount 0 so clients can
// tell it from damage; AttrSync carries the new HP. See proto.Damage.
func (w *World) applyHeal(caster, target *Entity, skillID, amount int) {
	if target == nil || target.Dead || !target.characterStats() {
		return
	}
	if amount > 0 {
		target.HP += amount
		if target.HP > target.MaxHP {
			target.HP = target.MaxHP
		}
	}
	w.send(target, proto.CmdS2CAttrSync, 0, w.attrSyncOf(target))
	w.broadcastDamage(caster, target, skillID, 0, false, false, false)
}

func (w *World) applyPoison(attacker, target *Entity, skill SkillTpl, mult float64, now time.Time) {
	if attacker == nil || target == nil {
		return
	}
	dps := int(math.Round(float64(attacker.Matk) * mult))
	if dps < 1 {
		dps = 1
	}
	target.PoisonDPS = dps
	target.PoisonFrom = attacker.ID
	target.PoisonSkill = skill.ID
	target.PoisonUntil = now.Add(time.Duration(skill.DurationMs) * time.Millisecond)
	target.poisonMs = 0
	if target.Kind == "monster" {
		w.aggro(target, attacker)
	}
}

func magicDamage(matk int, mult float64, mdef int) int {
	dmg := int(math.Round(float64(matk)*mult)) - mdef
	if dmg < 1 {
		return 1
	}
	return dmg
}

func healAmount(matk int, mult float64, flat int) int {
	n := int(math.Round(float64(matk)*mult)) + flat
	if n < 0 {
		return 0
	}
	return n
}

func effectiveMult(base float64, level int) float64 {
	if level < 1 {
		level = 1
	}
	if level > skillLevelMax {
		level = skillLevelMax
	}
	return base * float64(10+3*(level-1)) / 10
}

func skillLevel(e *Entity, id int) int {
	if e == nil || e.SkillLevel == nil {
		return 1
	}
	lv := e.SkillLevel[id]
	if lv < 1 {
		return 1
	}
	if lv > skillLevelMax {
		return skillLevelMax
	}
	return lv
}

func (w *World) gainSkillExp(e *Entity, skillID int) {
	if e == nil || e.Kind != "player" {
		return
	}
	if e.SkillLevel == nil {
		e.SkillLevel = map[int]int{}
	}
	if e.SkillExp == nil {
		e.SkillExp = map[int]int{}
	}
	lv := skillLevel(e, skillID)
	if e.SkillLevel[skillID] < 1 {
		e.SkillLevel[skillID] = lv
	}
	if lv >= skillLevelMax {
		return
	}
	e.SkillExp[skillID]++
	if e.SkillExp[skillID] < 30*lv {
		return
	}
	e.SkillExp[skillID] = 0
	e.SkillLevel[skillID] = lv + 1
	w.send(e, proto.CmdS2CSkillLevelUp, 0, proto.SkillLevelUp{SkillID: skillID, Level: lv + 1})
}

// applyDamage lands a hit. Defender gear (wings absorb, excellent dmgRed)
// and the mage shield shrink it; a player with excellent reflect sends a
// share of a monster's hit back. exc marks an excellent hit for clients.
func (w *World) applyDamage(attacker, target *Entity, skillID, amount int, now time.Time, exc bool, crit ...bool) {
	w.resolveDamage(attacker, target, skillID, amount, now, exc, len(crit) > 0 && crit[0], false)
}

func (w *World) resolveDamage(attacker, target *Entity, skillID, amount int, now time.Time, exc, isCrit, direct bool) {
	if target == nil || target.Dead || target.HP <= 0 || amount <= 0 || target.Kind == "npc" || target.Kind == "guard" || target.Invulnerable {
		return
	}
	// The one-second contest sweep may not yet have retired this opening.
	if c := w.contest; c != nil && c.mob == target {
		if opening, _ := c.cfg.window(now); opening != c.opening {
			return
		}
	}
	if target.wildSkin != 0 && target.HP <= 1 {
		return
	}
	var combo *proto.Combo
	if direct && w.content != nil {
		combo = w.content.Combo.skillHit(attacker, now, skillID)
		if combo != nil {
			combo.BaseDamage = amount
			amount += amount * combo.Bonus / 100
		}
	}
	amount, element := w.elementalDamage(attacker, target, amount)
	amount = mountedDamage(attacker, target, amount)
	cut := min(target.Gear.Absorb+target.Gear.DmgRed, 90)
	if shieldActive(target, now) {
		cut = min(cut+target.ShieldPct, 100)
	}
	if cut > 0 {
		amount = max(amount*(100-cut)/100, 1)
	}
	if attacker != nil && attacker.Kind == "player" {
		attacker.LastCombatAt = now
		if target.Kind == "player" {
			w.notePlayerHit(attacker, target, now)
		}
	}
	if target.Kind == "player" {
		w.stopFollow(target, "受到攻击，停止跟随")
		target.LastCombatAt = now
		if amount >= target.HP || amount*100 >= target.MaxHP*unseatPct {
			w.dismount(target)
		}
	}
	if c := w.contest; c != nil && c.mob == target && attacker != nil && attacker.Kind == "player" {
		c.hit(attacker, amount)
	}
	// Auto-attack must leave a window to tame; wild mounts expire without kill rewards.
	if target.wildSkin != 0 {
		amount = min(amount, target.HP-1)
	}
	w.invasion.hit(attacker, target, amount, now)
	w.mapEvent.credit(attacker, target.ID, min(amount, target.HP), now)
	if target.Kind == "monster" && !w.instance && target.SpawnIdx >= 0 && w.content != nil && target.TplID > 0 && target.TplID == w.content.BossRush.Target {
		w.rushHit(attacker, target, amount, now)
	}
	target.HP -= amount
	if target.HP < 0 {
		target.HP = 0
	}
	if w.OnDamage != nil {
		w.OnDamage(w, attacker, target, amount)
	}
	w.broadcastElementDamage(attacker, target, skillID, amount, exc, isCrit, false, element, combo)
	if target.Gear.Reflect > 0 && target.HP > 0 && attacker != nil && attacker.Kind == "monster" {
		w.applyDamage(target, attacker, 0, max(amount*target.Gear.Reflect/100, 1), now, false)
	}
	if target.HP > 0 {
		if target.Kind == "monster" {
			w.aggro(target, attacker)
		}
		return
	}
	if w.duel != nil {
		w.arenaPoint(target == w.duel.bot, now)
		return
	}
	if target.Kind == "monster" {
		w.killMonster(target, attacker, now)
		return
	}
	if target.Kind == "player" {
		w.killPlayer(target, attacker, now)
	}
}

func (w *World) broadcastDamage(attacker, target *Entity, skillID, amount int, exc, crit, miss bool) {
	w.broadcastElementDamage(attacker, target, skillID, amount, exc, crit, miss, "", nil)
}

func (w *World) broadcastElementDamage(attacker, target *Entity, skillID, amount int, exc, crit, miss bool, element string, combo *proto.Combo) {
	if target == nil {
		return
	}
	if miss && target.Kind == "player" {
		w.stopFollow(target, "受到攻击，停止跟随")
		target.LastCombatAt = time.Now()
	}
	msg := proto.Damage{
		Combo:       combo,
		Element:     element,
		AttackerID:  idOf(attacker),
		TargetID:    target.ID,
		SkillID:     skillID,
		Amount:      amount,
		TargetHP:    target.HP,
		TargetMaxHP: target.MaxHP,
		Exc:         exc,
		Crit:        crit,
		Miss:        miss,
	}
	seen := map[int64]struct{}{}
	sendAt := func(x, y int) {
		for _, id := range w.grid.Neighbors9(x, y) {
			if _, ok := seen[id]; ok {
				continue
			}
			seen[id] = struct{}{}
			w.sendID(id, proto.CmdS2CDamage, 0, msg)
		}
	}
	if attacker != nil {
		sendAt(attacker.X, attacker.Y)
	}
	sendAt(target.X, target.Y)
	if attacker != nil {
		if _, ok := seen[attacker.ID]; !ok {
			w.send(attacker, proto.CmdS2CDamage, 0, msg)
		}
	}
	if _, ok := seen[target.ID]; !ok {
		w.send(target, proto.CmdS2CDamage, 0, msg)
	}
}

func (w *World) killMonster(e *Entity, killer *Entity, now time.Time) {
	if e == nil || e.Dead {
		return
	}
	if r := w.invasion; r != nil && r.alive[e.ID] && now.Sub(r.start) < secs(r.def.Duration) {
		delete(r.alive, e.ID)
		r.kills++
		r.nextPush = now
	}
	e.Dead = true
	e.HP = 0
	e.TargetID = 0
	e.Path = nil
	e.PathIdx = 0
	w.broadcastDie(e, killer)
	w.endBossCast(e)
	if e.bossOwner != 0 {
		w.despawnMonsterQuiet(e)
		return
	}
	// Trials and raids pay at settlement, never for farming partial runs.
	ordinary := w.cave == nil && w.trial == nil && (w.dungeon == nil || w.dungeon.raid == nil && !w.dungeon.isCouple())
	if ordinary && killer != nil && killer.Kind == "player" && w.content != nil {
		w.advanceKill(killer)
		w.dropSecretKey(killer)
		w.dropRune(killer)
		w.dropArtifact(killer)
		if killer.afk != nil {
			killer.afk.Kills++
		}
		killer.ach.Kills++
		killer.recordKill(e.TplID, now)
		if w.tower == nil {
			w.dropCard(killer, e.TplID)
		}
		if every := w.content.Farm.Drop; every > 0 && killer.ach.Kills%every == 0 {
			killer.ach.Garden.Seeds[0]++
		}
		if w.content.Monsters[e.TplID].Boss {
			killer.ach.Bosses++
			w.circuitKill(killer, e.TplID, now)
			if w.tower == nil {
				w.dropEgg(killer, w.content.SpriteEvo.Boss)
				w.dropPetEgg(killer)
			}
		}
		killer.dirty = true
		w.dailyAction(killer, "kill")
		w.advanceKillQuests(killer, e.TplID)
		w.journalKill(killer, e, now)
		w.storyEvent(killer, "kill", e.TplID)
		if tpl := w.content.Monsters[e.TplID]; tpl.Boss {
			w.bountyEvent(killer, "boss", 0, 1, now)
		} else if tpl.Rank == "elite" {
			w.bountyEvent(killer, "elite", 0, 1, now)
			w.hunterKill(killer, now)
		}
		if !killer.Dead {
			if !killer.LastKillAt.IsZero() && now.Sub(killer.LastKillAt) <= 10*time.Second {
				killer.KillStreak++
			} else {
				killer.KillStreak = 1
			}
			killer.LastKillAt = now
			if tpl, ok := w.content.Monsters[e.TplID]; ok && tpl.Exp > 0 {
				exp := tpl.Exp
				if killer.KillStreak >= 10 {
					exp = max(exp+1, int(math.Round(float64(exp)*1.80)))
				} else if killer.KillStreak >= 5 {
					exp = max(exp+1, int(math.Round(float64(exp)*1.50)))
				} else if killer.KillStreak >= 2 {
					exp = max(exp+1, int(math.Round(float64(exp)*1.25)))
				}
				w.shareExp(killer, e, exp)
			}
			if killer.KillStreak >= 2 {
				hpGain := max(2, killer.MaxHP/30)
				mpGain := max(2, killer.MaxMP/25)
				killer.HP = min(killer.MaxHP, killer.HP+hpGain)
				killer.MP = min(killer.MaxMP, killer.MP+mpGain)
			}
			w.killHeal(killer)
		}
	}
	if ordinary && (killer == nil || killer.Kind != "guard") {
		w.rollDrops(e, killer, now)
	}

	neighbors := w.grid.Neighbors9(e.X, e.Y)
	w.grid.Remove(e.ID)
	delete(w.entities, e.ID)
	gone := proto.AOIDespawn{IDs: []int64{e.ID}}
	for _, id := range neighbors {
		if id == e.ID {
			continue
		}
		w.sendID(id, proto.CmdS2CAOIDespawn, 0, gone)
	}
	if e.SpawnIdx >= 0 && e.SpawnIdx < len(w.spawns) && w.content != nil {
		g := &w.spawns[e.SpawnIdx]
		if g.alive > 0 {
			g.alive--
		}
		sec := 10
		if tpl, ok := w.content.Monsters[e.TplID]; ok && tpl.RespawnSec > 0 {
			sec = tpl.RespawnSec
		}
		g.pending = append(g.pending, now.Add(time.Duration(sec)*time.Second))
		if g.alive == 0 {
			w.syncBossGroup(e.SpawnIdx, false)
		}
	}
	if c := w.contest; c != nil && c.mob == e {
		c.finish(w, killer, now)
	}
	w.caveKill(e, killer, now)
	w.secretKill(killer, now)
	if w.OnKill != nil {
		w.OnKill(w, e, killer)
	}
}

func (w *World) killPlayer(e *Entity, killer *Entity, now time.Time) {
	if e == nil || e.Dead {
		return
	}
	clearCombatStatus(e)
	if e.afk != nil {
		e.afk.Deaths++
	}
	w.fallMerc(e, now)
	e.Dead = true
	e.HP = 0
	w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncAt(e, now))
	e.Path = nil
	e.PathIdx = 0
	e.frac = 0
	e.ReviveAt = now.Add(playerReviveDelay)
	if w.war != nil && w.war.cfg.Wave > 0 {
		e.ReviveAt = w.war.nextWave(now)
	}
	zone := w.contest.inside(e)
	if zone {
		e.ReviveAt = now.Add(secs(w.contest.cfg.RespawnSec))
	}
	exempt := zone && !w.contest.cfg.PKPenalty
	if w.dungeon != nil {
		e.ReviveAt = time.Time{}
	}
	w.broadcastDie(e, killer)
	w.closeDuel(e, "切磋邀请已失效")
	w.cancelTrade(e.ID)
	if killer != nil && killer.Kind == "player" {
		if !exempt || !w.contest.inside(killer) {
			w.notePlayerKill(killer, e, now)
		}
	}
	if w.dungeon == nil {
		if w.war == nil && !exempt {
			w.murdererDrop(e, now)
		}
		w.grid.Remove(e.ID)
	} else {
		// Retain the AOI subscription for spectators, not a targetable body.
		w.dungeon.nextPush = time.Time{}
	}
	neighbors := w.grid.Neighbors9(e.X, e.Y)
	gone := proto.AOIDespawn{IDs: []int64{e.ID}}
	for _, id := range neighbors {
		if id == e.ID {
			continue
		}
		w.sendID(id, proto.CmdS2CAOIDespawn, 0, gone)
	}
	w.log.Info("player dead", "entity", e.ID, "name", e.Name, "killer", idOf(killer))
}

func (w *World) revivePlayer(e *Entity) {
	if e == nil || !e.Dead {
		return
	}
	// Dying in an event ends it for that player: revive in town.
	if w.instance && w.war == nil && w.dungeon == nil && w.returnHome(e) {
		return
	}
	x, y := 0, 0
	if w.terrain != nil {
		x, y = w.terrain.Spawn()
	}
	if w.dungeon != nil {
		x, y = 20, 7
	}
	if w.war != nil {
		x, y = w.war.respawn(e.warGuild)
	}
	e.X, e.Y = x, y
	e.HP = e.MaxHP
	e.MP = e.MaxMP
	e.Dead = false
	e.ReviveAt = time.Time{}
	clearCombatStatus(e)
	e.Path = nil
	e.PathIdx = 0
	e.frac = 0
	e.hpAcc, e.mpAcc = 0, 0
	w.grid.Add(e.ID, x, y)

	me := proto.AOISpawn{Entities: w.snapshots([]int64{e.ID})}
	// The owner needs the spawn too: it carries the new tile and full hp.
	w.send(e, proto.CmdS2CAOIspawn, 0, me)
	others := w.othersNear(x, y, e.ID)
	for _, id := range others {
		w.sendID(id, proto.CmdS2CAOIspawn, 0, me)
	}
	if len(others) > 0 {
		w.send(e, proto.CmdS2CAOIspawn, 0, proto.AOISpawn{Entities: w.snapshots(others)})
	}
	w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
	w.log.Info("player revive", "entity", e.ID, "name", e.Name, "x", x, "y", y)
}

func (w *World) broadcastDie(e, killer *Entity) {
	if e == nil {
		return
	}
	msg := proto.EntityDie{EntityID: e.ID, KillerID: idOf(killer)}
	if e.Kind == "player" && w.contest.inside(e) {
		msg.RespawnSec = w.contest.cfg.RespawnSec
	}
	seen := map[int64]struct{}{}
	for _, id := range w.grid.Neighbors9(e.X, e.Y) {
		seen[id] = struct{}{}
		w.sendID(id, proto.CmdS2CEntityDie, 0, msg)
	}
	if _, ok := seen[e.ID]; !ok {
		w.send(e, proto.CmdS2CEntityDie, 0, msg)
	}
}

func (w *World) grantExp(e *Entity, gain int) {
	if e == nil || e.Kind != "player" || e.Dead || gain <= 0 {
		return
	}
	gain *= w.timedMultiplier("exp")
	gain += gain * w.castleBonus(e).Exp / 100
	if w.comebackDay(e, time.Now()) > 0 {
		gain += gain * w.content.Comeback.ExpPct / 100
	}
	if w.realm != nil && w.realm.guilds != nil {
		if pct := w.realm.guilds.bonusPct(e.AccountID); pct > 0 {
			gain += gain * pct / 100
		}
	}
	gain += gain * w.coupleBonus(e.AccountID) / 100
	gain += gain * w.mentorBonus(e.AccountID) / 100
	gain += gain * w.spriteBonus(e, 3) / 100
	gain += gain * e.Gear.SetExpPct / 100
	if e.afk != nil {
		e.afk.XP += gain
	}
	leveled := w.applyExp(e, gain)
	if leveled {
		w.savePlayer(e)
	}
	w.sendExpGain(e, leveled)
}

// applyExp changes only player state so bag transactions can persist before notifying.
func (w *World) applyExp(e *Entity, gain int) bool {
	if e.Level < 1 {
		e.Level = 1
	}
	e.Exp += gain
	leveled := false
	for n := 0; n < 100; n++ {
		need := w.expToNext(e.Level)
		if e.Exp < need {
			break
		}
		e.Exp -= need
		e.Level++
		e.FreePoints += freePointsPerLevel
		leveled = true
	}
	if leveled {
		w.recompute(e, true)
	}
	return leveled
}

func (w *World) sendExpGain(e *Entity, leveled bool) {
	if leveled {
		w.send(e, proto.CmdS2CSkillSync, 0, skillSyncOf(w, e))
		w.reportMarriage(e)
		w.reportMentor(e)
		w.publishDefense(e)
	}
	w.send(e, proto.CmdS2CExpGain, 0, proto.ExpGain{
		EntityID:   e.ID,
		Exp:        e.Exp,
		Level:      e.Level,
		LeveledUp:  leveled,
		HP:         e.HP,
		MaxHP:      e.MaxHP,
		MP:         e.MP,
		MaxMP:      e.MaxMP,
		Atk:        e.Atk,
		Def:        e.Def,
		Matk:       e.Matk,
		Mdef:       e.Mdef,
		Str:        e.Str,
		Agi:        e.Agi,
		Vit:        e.Vit,
		Ene:        e.Ene,
		FreePoints: e.FreePoints,
	})
}

// rollDrops spills a dead monster's loot: its table (equipment may roll
// excellent options), jewels, and gold (raised by the killer's goldKill).
func (w *World) rollDrops(e, killer *Entity, now time.Time) {
	if e == nil || w.content == nil {
		return
	}
	tpl, ok := w.content.Monsters[e.TplID]
	if !ok {
		return
	}
	var spawned []proto.DropInfo
	add := func(it Item) {
		spawned = append(spawned, w.spawnDrop(e.X, e.Y, it, now))
	}
	loot := w.lootAt(now)
	before := 0
	if killer != nil {
		before = killer.ach.ExcellentMisses
	}
	for range loot {
		w.rollItems(tpl, killer, add)
	}
	if w.focusKill(killer, tpl) || (killer != nil && killer.ach.ExcellentMisses != before) {
		w.send(killer, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(killer))
	}
	if gold := w.rollGold(tpl) * loot; gold > 0 {
		if killer != nil {
			pct := killer.Gear.GoldKill + w.castleBonus(killer).Gold
			if w.realm != nil && w.realm.guilds != nil {
				pct += w.realm.guilds.goldPct(killer.AccountID)
			}
			gold = gold * (100 + pct) / 100
		}
		add(Item{TplID: 0, Count: gold})
	}
	if len(spawned) > 0 {
		w.broadcastAt(e.X, e.Y, proto.CmdS2CDropSpawn, proto.DropSpawn{Drops: spawned})
	}
}

func (w *World) rollItems(tpl MonsterTpl, killer *Entity, add func(Item)) {
	for _, d := range tpl.Drops {
		if d.Count <= 0 || d.Chance <= 0 {
			continue
		}
		if d.Chance < 1 && w.rollFloat() >= d.Chance {
			continue
		}
		it := Item{TplID: d.TplID, Count: d.Count}
		if itTpl, known := w.itemTpl(d.TplID); known {
			it.Exc = w.rollExcellent(itTpl, tpl.Boss, killer)
			if len(it.Exc) > 0 {
				w.announceExcellent(killer, tpl, itTpl)
			}
			// Lucky-drop roll: equipment only, ordinary 10% / boss 20%.
			if known && itTpl.Type == "equip" && w.rollFloat() < float64(w.luckDropPct(tpl.Boss))/100.0 {
				it.Luck = true
			}
		}
		add(it)
	}
	if !tpl.Static {
		if tpl.Boss {
			for _, id := range w.rollGem(nil, w.content.Gems.Boss) {
				add(Item{TplID: id, Count: 1})
			}
		}
		chance := 0
		if tpl.Boss {
			chance = w.content.Treasure.Boss
		} else if tpl.Rank == "elite" {
			chance = w.content.Treasure.Elite
		}
		if chance > 0 && w.rollIntn(100) < chance {
			add(Item{TplID: tplTreasure, Count: 1})
		}
		for _, j := range jewelDrop {
			chance := j.chance
			if tpl.Boss {
				chance = j.boss
			}
			if w.rollFloat() < chance {
				add(Item{TplID: j.tpl, Count: 1})
			}
		}
	}
}

// spawnDrop puts it on the ground near (x, y) and returns what clients see.
// Callers broadcast the 1019; tplId 0 is gold.
func (w *World) spawnDrop(x, y int, it Item, now time.Time) proto.DropInfo {
	x, y = w.dropTile(x, y)
	drop := &Drop{
		Pity: it.Pity, Reforge: it.Reforge, ID: w.allocID(), TplID: it.TplID, Count: it.Count, Level: it.Level, Exc: it.Exc, Luck: it.Luck,
		X: x, Y: y, Expire: now.Add(dropLifetime),
	}
	if w.drops == nil {
		w.drops = make(map[int64]*Drop)
	}
	w.drops[drop.ID] = drop
	return proto.DropInfo{ID: drop.ID, TplID: drop.TplID, Count: drop.Count, X: x, Y: y, Lvl: drop.Level, Exc: drop.Exc, Luck: drop.Luck}
}

// luckDropPct returns the per-kill lucky-drop chance for ordinary / boss kills.
func (w *World) luckDropPct(boss bool) int {
	r := w.content.combatRules()
	if boss {
		return r.LuckDropPctBoss
	}
	return r.LuckDropPct
}

func (w *World) dropTile(x, y int) (int, int) {
	if w.terrain == nil || w.terrain.IsWalkable(x, y) {
		return x, y
	}
	nx, ny, ok := w.randomWalkable(x, y, 2)
	if !ok {
		return x, y
	}
	return nx, ny
}

func (w *World) playerBySession(sessionID string) *Entity {
	id, ok := w.bySession[sessionID]
	if !ok {
		return nil
	}
	e := w.entities[id]
	w.noteCmdActor(e)
	return e
}

func (w *World) tickRegen(dt float64) {
	if dt <= 0 {
		return
	}
	now := time.Now()
	for _, e := range w.entities {
		if e == nil || e.Kind != "player" || e.Dead || e.MaxHP <= 0 {
			continue
		}
		hpRate := hpRegenPerSec
		mpRate := mpRegenPerSec
		if !e.LastCombatAt.IsZero() && now.Sub(e.LastCombatAt) >= 4*time.Second {
			hpRate = math.Max(6.0, float64(e.MaxHP)*0.06)
			mpRate = math.Max(6.0, float64(e.MaxMP)*0.08)
		}
		e.hpAcc += dt * hpRate
		e.mpAcc += dt * mpRate
		for e.hpAcc >= 1 && e.HP < e.MaxHP {
			e.HP++
			e.hpAcc--
		}
		if e.HP >= e.MaxHP {
			e.hpAcc = 0
		}
		for e.mpAcc >= 1 && e.MP < e.MaxMP {
			e.MP++
			e.mpAcc--
		}
		if e.MP >= e.MaxMP {
			e.mpAcc = 0
		}
	}
}

func (w *World) tickRevive(now time.Time) {
	for _, e := range w.entities {
		if e == nil || e.Kind != "player" || !e.Dead || e.ReviveAt.IsZero() {
			continue
		}
		if now.Before(e.ReviveAt) {
			continue
		}
		w.revivePlayer(e)
	}
}

func (w *World) tickDrops(now time.Time) {
	for id, d := range w.drops {
		if d != nil && d.roll != nil && !now.Before(d.roll.until) {
			w.finishRoll(d)
			continue
		}
		if d == nil || now.Before(d.Expire) {
			continue
		}
		x, y := d.X, d.Y
		delete(w.drops, id)
		w.broadcastAt(x, y, proto.CmdS2CDropDespawn, proto.DropDespawn{IDs: []int64{id}})
	}
}

func (w *World) broadcastAt(x, y int, cmd uint16, payload any) {
	for _, id := range w.grid.Neighbors9(x, y) {
		w.sendID(id, cmd, 0, payload)
	}
}

func (w *World) inView(x, y int, id int64) bool {
	for _, nid := range w.grid.Neighbors9(x, y) {
		if nid == id {
			return true
		}
	}
	return false
}

func (w *World) attrSyncOf(e *Entity) proto.AttrSync {
	return w.attrSyncAt(e, time.Now())
}

// attrSyncAt builds AttrSync with buff remaining times measured at now.
func (w *World) attrSyncAt(e *Entity, now time.Time) proto.AttrSync {
	if e == nil {
		return proto.AttrSync{Buffs: []proto.BuffState{}}
	}
	return proto.AttrSync{
		TerritoryAttack: e.territoryAttack,
		Buffs:           buffsOf(e, now),
		AttackRate:      int(math.Round(w.attackRateOf(e, false))),
		DefenseRate:     int(math.Round(w.defenseRateOf(e, false))),
		Power:           w.combatPower(e),
		CritRatePct:     w.critRatePct(e),
		ExcRatePct:      e.Gear.ExcRate,
		EntityID:        e.ID,
		HP:              e.HP,
		MaxHP:           e.MaxHP,
		MP:              e.MP,
		MaxMP:           e.MaxMP,
		Level:           e.Level,
		Rebirth:         e.Rebirth,
		Merc:            w.mercState(e, now),
		Advance:         w.advanceState(e),
		RebirthOffer:    w.rebirthOffer(e),
		Exp:             e.Exp,
		Atk:             e.Atk,
		Def:             e.Def,
		Matk:            e.Matk,
		Mdef:            e.Mdef,
		Str:             e.Str,
		Agi:             e.Agi,
		Vit:             e.Vit,
		Ene:             e.Ene,
		FreePoints:      e.FreePoints,
	}
}

func defaultExpCurve() ExpCurve {
	return ExpCurve{Coeff: 12, Power: 2.2, Linear: 8, Rate: 10}
}

// ToNext is the exp still needed to leave this level.
func (c ExpCurve) ToNext(level int) int {
	if level < 1 {
		level = 1
	}
	if c.Coeff <= 0 || c.Power <= 0 {
		c = defaultExpCurve()
	}
	rate := c.Rate
	if rate < 1 {
		rate = 10
	}
	raw := math.Floor(c.Coeff*math.Pow(float64(level), c.Power) + c.Linear*float64(level))
	need := int(raw) / rate
	if need < 1 {
		need = 1
	}
	return need
}

func (w *World) expToNext(level int) int {
	if w != nil && w.content != nil && w.content.Exp.Coeff > 0 {
		return w.content.Exp.ToNext(level)
	}
	return defaultExpCurve().ToNext(level)
}

// buffsOf lists e's active timed buffs; never nil so JSON carries "buffs":[].
func buffsOf(e *Entity, now time.Time) []proto.BuffState {
	out := []proto.BuffState{}
	if petrified(e, now) {
		out = append(out, proto.BuffState{SkillID: proto.PetrifySkillID, RemainMs: max(int(e.PetrifiedUntil.Sub(now).Milliseconds()), 1)})
	}
	if !shieldActive(e, now) || e.ShieldSkill <= 0 {
		return out
	}
	return append(out, proto.BuffState{SkillID: e.ShieldSkill, RemainMs: max(int(e.ShieldUntil.Sub(now).Milliseconds()), 1)})
}

func shieldActive(e *Entity, now time.Time) bool {
	return e != nil && e.ShieldPct > 0 && !e.ShieldUntil.IsZero() && !now.After(e.ShieldUntil)
}

func clearPoison(e *Entity) {
	if e == nil {
		return
	}
	e.PoisonUntil = time.Time{}
	e.PoisonDPS = 0
	e.PoisonFrom = 0
	e.PoisonSkill = 0
	e.poisonMs = 0
}

func clearCombatStatus(e *Entity) {
	if e == nil {
		return
	}
	e.combo = comboChain{}
	e.PetrifiedUntil = time.Time{}
	e.ShieldUntil = time.Time{}
	e.ShieldPct = 0
	e.ShieldSkill = 0
	clearPoison(e)
}

// tickBuffs applies poison once per elapsed second. dt is converted to whole
// milliseconds so 10 ticks of 100ms do not drift past the 1 second boundary.
func (w *World) tickBuffs(dt float64, now time.Time) {
	if w == nil || dt <= 0 {
		return
	}
	ms := int(math.Round(dt * 1000))
	if ms <= 0 {
		return
	}
	w.expirePetrify(now)
	w.expireShields(now)
	ids := make([]int64, 0)
	for id, e := range w.entities {
		if e != nil && !e.Dead && e.PoisonDPS > 0 {
			ids = append(ids, id)
		}
	}
	for _, id := range ids {
		e := w.entities[id]
		if e == nil || e.Dead || e.PoisonDPS <= 0 {
			continue
		}
		if !e.PoisonUntil.IsZero() && now.After(e.PoisonUntil) {
			clearPoison(e)
			continue
		}
		e.poisonMs += ms
		for e != nil && !e.Dead && e.PoisonDPS > 0 && e.poisonMs >= 1000 {
			if !e.PoisonUntil.IsZero() && now.After(e.PoisonUntil) {
				clearPoison(e)
				break
			}
			e.poisonMs -= 1000
			src := w.entities[e.PoisonFrom]
			w.applyDamage(src, e, e.PoisonSkill, e.PoisonDPS, now, false)
			e = w.entities[id]
		}
	}
}

// expireShields clears lapsed shields and pushes the owner an AttrSync whose
// empty buffs list removes the icon, so expiry is server-timed, not guessed.
func (w *World) expireShields(now time.Time) {
	for _, e := range w.entities {
		if e == nil || e.ShieldSkill <= 0 || shieldActive(e, now) {
			continue
		}
		e.ShieldUntil = time.Time{}
		e.ShieldPct = 0
		e.ShieldSkill = 0
		w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncAt(e, now))
	}
}

func idOf(e *Entity) int64 {
	if e == nil {
		return 0
	}
	return e.ID
}

func chebyshevXY(x1, y1, x2, y2 int) int {
	dx := abs(x1 - x2)
	dy := abs(y1 - y2)
	if dx > dy {
		return dx
	}
	return dy
}

// tryDash accepts direction, never distance or a client-supplied destination.
// Reuse canStep (terrain, event blockers, bounds and diagonal corners).
func (w *World) tryDash(e *Entity, skill SkillTpl, direction *proto.Point, now time.Time) (bool, string) {
	if last, ok := e.SkillCD[skill.ID]; ok && now.Sub(last) < time.Duration(skill.CDMs)*time.Millisecond {
		return false, msgSkillCooling
	}
	if e.MP < skill.MP {
		return false, msgNotEnoughMP
	}
	dir := e.Facing
	if direction != nil {
		dir = Point{X: direction.X, Y: direction.Y}
	}
	if abs(dir.X) > 1 || abs(dir.Y) > 1 || (dir.X == 0 && dir.Y == 0) {
		return false, msgBadPayload
	}
	start := Point{X: e.X, Y: e.Y}
	cur := start
	end := start
	traversed := []Point{start}
	for i := 0; i < skill.Range; i++ {
		nx, ny := cur.X+dir.X, cur.Y+dir.Y
		if !w.canStep(cur.X, cur.Y, nx, ny) {
			break
		}
		blockedBySolidEntity := false
		occupiedAny := false
		for _, other := range w.entities {
			if other.ID != e.ID && !other.Dead && other.X == nx && other.Y == ny {
				occupiedAny = true
				if other.Kind != "monster" {
					blockedBySolidEntity = true
					break
				}
			}
		}
		if blockedBySolidEntity {
			break
		}
		cur = Point{X: nx, Y: ny}
		traversed = append(traversed, cur)
		if !occupiedAny {
			end = cur
		}
	}
	if end == start {
		return false, "dash blocked"
	}
	if e.SkillCD == nil {
		e.SkillCD = make(map[int]time.Time)
	}
	e.MP -= skill.MP
	e.SkillCD[skill.ID] = now
	e.LastCombatAt = now
	w.dismount(e)
	e.DashUntil = now.Add(200 * time.Millisecond)
	e.Facing = dir
	e.setPath(nil, false)
	e.X, e.Y = end.X, end.Y
	entered, left := w.grid.Move(e.ID, e.X, e.Y)
	w.emitVisibility(e, entered, left)
	speed := math.Hypot(float64(end.X-start.X), float64(end.Y-start.Y)) / 0.2
	payload := proto.EntityMove{EntityID: e.ID, Path: toProtoPath([]Point{start, end}), Speed: speed, SkillID: skill.ID}
	seen := map[int64]bool{}
	for _, p := range []Point{start, end} {
		for _, id := range w.grid.Neighbors9(p.X, p.Y) {
			if !seen[id] {
				w.sendID(id, proto.CmdS2CEntityMove, 0, payload)
				seen[id] = true
			}
		}
	}
	// 突进穿过怪物与落地时触发小型顺劈冲击，让前期低等级也能用位移穿过怪群并打伤害
	if skill.ID == 1 {
		w.dashCleave(e, traversed, skill, now)
	}
	if skill.MP > 0 {
		w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncAt(e, now))
	}
	return true, msgOK
}

func (w *World) dashCleave(e *Entity, traversed []Point, skill SkillTpl, now time.Time) {
	if e == nil || e.Kind != "player" {
		return
	}
	hitSet := make(map[int64]*Entity)
	var targets []*Entity
	for _, other := range w.entities {
		if other == nil || other.ID == e.ID || other.Dead || other.HP <= 0 || other.Kind != "monster" || other.Invulnerable {
			continue
		}
		near := chebyshevXY(e.X, e.Y, other.X, other.Y) <= 1
		if !near {
			for _, pt := range traversed {
				if pt.X == other.X && pt.Y == other.Y {
					near = true
					break
				}
			}
		}
		if near && hitSet[other.ID] == nil {
			hitSet[other.ID] = other
			targets = append(targets, other)
		}
	}
	if len(targets) == 0 {
		return
	}
	power := max(e.Atk, e.Matk)
	for _, tgt := range targets {
		dmg := max(1, int(math.Round(float64(power)*0.95))-tgt.Def)
		w.resolveDamage(e, tgt, skill.ID, dmg, now, false, false, true)
	}
}
