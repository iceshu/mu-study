package game

import (
	"encoding/json"
	"fmt"
	"math/rand/v2"
	"slices"
	"strings"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

// MU gear rules. Upgrade rates, costs, failure levels and flat bonuses live
// in configs/upgrades.yaml. Legacy chaos/excellent rules below are unchanged.
const (
	tplBless = 201 // 祝福宝石: +0..+5 -> +1, always succeeds
	tplSoul  = 202 // 灵魂宝石: +6..+8 -> +1 at soulRate, else -1 (never below +6)
	tplChaos = 203 // 玛雅之石: chaos machine wings
	tplLife  = 204 // 生命宝石: additional option (add:N) via enhance or chaos
	tplSeed  = 205 // 攻防种子宝石: socket:N

	blessCap    = 6 // bless takes an item up to +6
	maxEnhance  = 15
	soulRatePct = 50
	// enhanceStep is the flat bonus per level: weapon atk (and staff matk),
	// armor def. Wings get wingStepPct to both dmgUp and absorb instead.
	enhanceStep = 3
	wingStepPct = 2

	// Excellent drop odds and jewel drop odds per kill. Boss values replace
	// the normal ones.
	excChance     = 0.08
	excChanceBoss = 0.45
	chaosGold     = 5000
	chaosMinLevel = 4
	chaosBasePct  = 20
	chaosCapPct   = 75

	msgNeedBless   = "need bless"
	msgNeedSoul    = "need soul"
	msgMaxLevel    = "max level"
	msgNotJewel    = "not a jewel"
	msgBadMaterial = "bad material"
	msgNoChaosItem = "need chaos jewel"
	msgNoBaseItem  = "need +4 item"
	msgNoSocket    = "no socket"
)

var jewelDrop = []struct {
	tpl          int
	chance, boss float64
}{
	{tplBless, 0.030, 0.35},
	{tplSoul, 0.022, 0.30},
	{tplChaos, 0.015, 0.25},
}

// Excellent option pools. Weapons get offence, everything else defence.
// Wings never roll excellent.
var (
	weaponExc = []string{"excDmg", "atkLvl", "atkPct", "hpKill", "mpKill"}
	armorExc  = []string{"hpPct", "mpPct", "dmgRed", "reflect", "goldKill"}
)

// gearBonus is what combat reads from worn gear, recomputed with stats.
// Percent fields are whole percents.
type gearBonus struct {
	EnhanceSum     int
	GearCrit       int // gems + sets
	SetExpPct      int
	ExcellentCount int // actual excellent options only, not add/socket markers
	WingTier       int
	ExcRate        int // chance of an excellent hit (x1.5)
	DmgUp          int // wings: outgoing damage
	Absorb         int // wings: incoming damage
	DmgRed         int // excellent dmgRed: incoming damage
	Reflect        int // excellent reflect: share of a monster's hit sent back
	HPKill         int // pieces with hpKill: each heals MaxHP/8 per kill
	MPKill         int // pieces with mpKill: each restores MaxMP/8 per kill
	GoldKill       int // extra gold from kills
	Luck           int // number of worn pieces carrying the lucky flag
}

// excPool is the option pool of an item, nil when it cannot be excellent.
func excPool(tpl ItemTpl) []string {
	switch {
	case tpl.Type != "equip" || tpl.Slot == "wings":
		return nil
	case tpl.Slot == "weapon":
		return weaponExc
	default:
		return armorExc
	}
}

func validExc(tpl ItemTpl, code string) bool {
	for _, c := range excPool(tpl) {
		if c == code {
			return true
		}
	}
	return false
}

// gearTotals adds worn items into the naked stats.
//
// Flat stacking order on attack/defense (before percent options):
//  1. item base (tpl Atk/Def)
//  2. enhance (per-level bonus from upgrades.yaml kind=enhance)
//  3. add / 追加 (add:N — targets 1/2/3 = +4/+8/+12; higher ranks keep +4*N)
//  4. socket / 镶嵌 (socket:N — +5 each, up to 5 sockets)
//  5. set / 套装 (sum of every configured tier whose piece count is met)
//  6. atkLvl excellent flat (level/20 per stack)
//
// Then percent options (atkPct, hpPct, mpPct).
// Caps: enhance ≤15, add ≤7, socket ≤5, set = sum of matching tiers only.
func (w *World) gearTotals(e *Entity, hp, mp, dmgMin, dmgMax, def, matk, mdef int) (int, int, int, int, int, int, int, gearBonus) {
	var g gearBonus
	atkPct, hpPct, mpPct, atkLvl := 0, 0, 0, 0
	for slot, it := range e.Equip {
		tpl, ok := w.itemTpl(it.TplID)
		if !ok {
			continue
		}
		word := w.content.Runeword.match(it)
		dmgMin += word.Attack
		dmgMax += word.Attack
		matk += word.Attack
		def += word.Defense
		g.EnhanceSum += it.Level
		hp += tpl.HP
		mp += tpl.MP
		if tpl.AtkMin != 0 || tpl.AtkMax != 0 {
			dmgMin += tpl.AtkMin
			dmgMax += tpl.AtkMax
		} else if tpl.Atk != 0 {
			dmgMin += tpl.Atk
			dmgMax += tpl.Atk
		}
		def += tpl.Def
		matk += tpl.Matk
		mdef += tpl.Mdef
		step := 0
		for _, r := range w.upgradeRules() {
			if r.Kind == "enhance" && r.Target <= it.Level {
				step += r.Bonus
			}
		}
		if len(w.upgradeRules()) == 0 {
			step = enhanceStep * it.Level
		}
		// enhance → add → socket (all flat; upgradeBonus = add+socket).
		up := step + w.addBonus(it) + w.socketBonus(it)
		switch slot {
		case "weapon":
			dmgMin += up
			dmgMax += up
			if tpl.Matk > 0 {
				matk += up
			}
		case "wings":
			// configs/items.yaml: first generation 401–403, second 411–413.
			g.WingTier = 1
			if it.TplID >= 411 && it.TplID <= 413 {
				g.WingTier = 2
			}
			g.DmgUp += tpl.DmgUp + wingStepPct*it.Level
			g.Absorb += tpl.Absorb + wingStepPct*it.Level
		default:
			def += up
		}
		remaining := w.gemSlots(it)
		for _, code := range it.Exc {
			if id := w.gemID(code); id > 0 && remaining > 0 {
				remaining--
				gem := w.content.Items[id].Gem
				switch gem.Stat {
				case "atk":
					dmgMin += gem.Value
					dmgMax += gem.Value
					if classOf(w.content, e.Class).MatkFromEne {
						matk += gem.Value
					}
				case "def":
					def += gem.Value
				case "hp":
					hp += gem.Value
				case "crit":
					g.GearCrit += gem.Value
				}
				continue
			}
			if validExc(tpl, code) {
				g.ExcellentCount++
			}
			switch code {
			case "excDmg":
				g.ExcRate += 10
			case "atkLvl":
				atkLvl++
			case "atkPct":
				atkPct += 2
			case "hpKill":
				g.HPKill++
			case "mpKill":
				g.MPKill++
			case "hpPct":
				hpPct += 4
			case "mpPct":
				mpPct += 4
			case "dmgRed":
				g.DmgRed += 4
			case "reflect":
				g.Reflect += 5
			case "goldKill":
				g.GoldKill += 30
			}
		}
		if it.Luck {
			g.Luck++
		}
	}
	bonus := w.setBonus(e)
	dmgMin += bonus.Atk
	dmgMax += bonus.Atk
	matk += bonus.Matk
	def += bonus.Def
	hp += bonus.HP
	g.GearCrit += bonus.CritPct
	g.SetExpPct = bonus.ExpPct
	lv := atkLvl * e.Level / 20
	dmgMin, dmgMax, matk = dmgMin+lv, dmgMax+lv, matk+lv
	dmgMin = dmgMin * (100 + atkPct) / 100
	dmgMax = dmgMax * (100 + atkPct) / 100
	matk = matk * (100 + atkPct) / 100
	hp = hp * (100 + hpPct) / 100
	mp = mp * (100 + mpPct) / 100
	return hp, mp, dmgMin, dmgMax, def, matk, mdef, g
}

// rollFloat and rollIntn use the world's injected source in tests.
func (w *World) rollFloat() float64 {
	if w.rnd != nil {
		return w.rnd.Float64()
	}
	return rand.Float64()
}

func (w *World) rollIntn(n int) int {
	if w.rnd != nil {
		return w.rnd.IntN(n)
	}
	return rand.IntN(n)
}

// killHeal is the excellent hpKill/mpKill reward: MaxHP/8 (MaxMP/8) per
// piece carrying the option, on every kill.
func (w *World) killHeal(e *Entity) {
	if e.Gear.HPKill == 0 && e.Gear.MPKill == 0 {
		return
	}
	e.HP = min(e.HP+e.MaxHP/8*e.Gear.HPKill, e.MaxHP)
	e.MP = min(e.MP+e.MaxMP/8*e.Gear.MPKill, e.MaxMP)
	w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
}

// announceExcellent tells the realm about an excellent drop.
func (w *World) announceExcellent(killer *Entity, mob MonsterTpl, item ItemTpl) {
	if killer != nil && killer.Kind == "player" {
		w.announce(fmt.Sprintf("「%s」打倒%s，掉落了卓越的 %s！", killer.Name, mob.Name, item.Name), "drop")
		return
	}
	w.announce(fmt.Sprintf("%s掉落了卓越的 %s！", mob.Name, item.Name), "drop")
}

const excellentEvery = 20

// rollExcellent gives a dropped equipment piece 0, 1, or 2 distinct options.
func (w *World) rollExcellent(tpl ItemTpl, boss bool, killer *Entity) []string {
	pool := excPool(tpl)
	if pool == nil {
		return nil
	}
	chance := excChance
	if boss {
		chance = excChanceBoss
	}
	hit := w.rollFloat() < chance
	if killer != nil && killer.Kind == "player" {
		killer.dirty = true
		killer.ach.ExcellentMisses++
		hit = hit || killer.ach.ExcellentMisses >= excellentEvery
		if hit {
			killer.ach.ExcellentMisses = 0
		}
	}
	if !hit {
		return nil
	}
	first := w.rollIntn(len(pool))
	out := []string{pool[first]}
	if w.rollIntn(2) == 0 {
		second := (first + 1 + w.rollIntn(len(pool)-1)) % len(pool)
		out = append(out, pool[second])
	}
	return out
}

// ---- unsocket (1097/1098) ----

func (w *World) onUnsocket(sess *net.Session, f proto.Frame) {
	var req proto.UnsocketReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CUnsocketResult, f.Seq, proto.UnsocketResult{OK: false, Msg: msgBadPayload})
		return
	}
	seq := f.Seq
	w.post(func(w *World) { w.handleUnsocket(sess, seq, req.ItemSlot, req.JewelSlot, req.Socket) })
}

func (w *World) handleUnsocket(sess *net.Session, seq uint32, itemSlot, jewelSlot, socket int) {
	e := w.playerOf(sess)
	res := w.tryUnsocket(e, itemSlot, jewelSlot, socket)
	if res.OK {
		w.savePlayer(e)
	}
	if sess != nil {
		_ = sess.Send(proto.CmdS2CUnsocketResult, seq, res)
	}
	if res.OK {
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	}
}

// ---- enhancement (1045/1046) ----

func (w *World) onEnhance(sess *net.Session, f proto.Frame) {
	var req proto.EnhanceReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CEnhanceResult, f.Seq, proto.EnhanceResult{OK: false, Msg: msgBadPayload})
		return
	}
	seq := f.Seq
	w.post(func(w *World) { w.handleEnhance(sess, seq, req.ItemSlot, req.JewelSlot, req.UseCharm) })
}

func (w *World) handleEnhance(sess *net.Session, seq uint32, itemSlot, jewelSlot int, useCharm ...bool) {
	e := w.playerOf(sess)
	res := w.tryEnhance(e, itemSlot, jewelSlot, useCharm...)
	if res.OK {
		if res.Success {
			e.ach.Enhance = max(e.ach.Enhance, res.Level)
		}
		w.dailyAction(e, "enhance")
		w.savePlayer(e)
	}
	if sess != nil {
		_ = sess.Send(proto.CmdS2CEnhanceResult, seq, res)
	}
	if res.OK {
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		w.advanceGuide(e, guideEnhance)
	}
}

// tryEnhance applies a configured enhancement/addition/socket jewel to a bag
// item. Accepted attempts consume materials even on failure. The legacy path
// is retained for content-free fixtures; production loads upgrades.yaml.
func (w *World) tryEnhance(e *Entity, itemSlot, jewelSlot int, useCharm ...bool) proto.EnhanceResult {
	res := proto.EnhanceResult{ItemSlot: itemSlot}
	switch {
	case e == nil:
		res.Msg = msgNotInGame
		return res
	case e.Dead:
		res.Msg = msgDead
		return res
	case itemSlot < 0 || itemSlot >= bagCapacity(e) || jewelSlot < 0 || jewelSlot >= bagCapacity(e) || itemSlot == jewelSlot:
		res.Msg = msgBadSlot
		return res
	}
	item, jewel := e.Inv[itemSlot], e.Inv[jewelSlot]
	res.Level = item.Level
	tpl, ok := w.itemTpl(item.TplID)
	if slotEmpty(item) || !ok || tpl.Type != "equip" {
		res.Msg = msgNotEquip
		return res
	}
	charm := len(useCharm) > 0 && useCharm[0]
	if len(w.upgradeRules()) > 0 {
		return w.applyUpgrade(e, itemSlot, jewelSlot, charm)
	}
	if charm {
		res.Msg = msgNoCharm
		return res
	}
	if slotEmpty(jewel) || (jewel.TplID != tplBless && jewel.TplID != tplSoul) {
		res.Msg = msgNotJewel
		return res
	}
	switch {
	case item.Level >= maxEnhance:
		res.Msg = msgMaxLevel
		return res
	case item.Level < blessCap && jewel.TplID != tplBless:
		res.Msg = msgNeedBless
		return res
	case item.Level >= blessCap && jewel.TplID != tplSoul:
		res.Msg = msgNeedSoul
		return res
	}
	e.Inv[jewelSlot].Count--
	if e.Inv[jewelSlot].Count <= 0 {
		e.Inv[jewelSlot] = Item{}
	}
	success := jewel.TplID == tplBless || w.rollIntn(100) < soulRatePct
	if success {
		e.Inv[itemSlot].Level++
	} else if e.Inv[itemSlot].Level > blessCap {
		e.Inv[itemSlot].Level--
	}
	res.OK, res.Msg, res.Success, res.Level = true, msgOK, success, e.Inv[itemSlot].Level
	return res
}

// ---- chaos machine (1047/1048) ----

func (w *World) onChaos(sess *net.Session, f proto.Frame) {
	var req proto.ChaosReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CChaosResult, f.Seq, proto.ChaosResult{OK: false, Msg: msgBadPayload})
		return
	}
	seq := f.Seq
	w.post(func(w *World) { w.handleChaos(sess, seq, req.NpcID, req.Slots) })
}

func (w *World) handleChaos(sess *net.Session, seq uint32, npcID int, slots []int) {
	e := w.playerOf(sess)
	res := w.tryChaos(e, npcID, slots)
	if res.OK {
		w.savePlayer(e)
	}
	if sess != nil {
		_ = sess.Send(proto.CmdS2CChaosResult, seq, res)
	}
	if res.OK {
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	}
}

// tryChaos combines at a chaos NPC.
//
// Recipes sharing the same command:
//   - Wings2: class gen-1 wings + one excellent equip + chaos jewel (recipes).
//   - Addition (追加): Jewel of Life (204) + one non-wing equip. Reuses the
//     upgrades.yaml kind=add channel (add:N → +4/+8/+12 for N=1..3).
//   - Wings: Jewel of Chaos + one +4 equip + optional bless/soul stacks.
func (w *World) tryChaos(e *Entity, npcID int, slots []int) proto.ChaosResult {
	res := proto.ChaosResult{}
	if e == nil {
		res.Msg = msgNotInGame
		return res
	}
	if e.Dead {
		res.Msg = msgDead
		return res
	}
	npc, tpl, ok := w.findNPC(npcID)
	if !ok || tpl.Type != "chaos" {
		res.Msg = msgNotFound
		return res
	}
	if chebyshevXY(e.X, e.Y, npc.X, npc.Y) > talkRange {
		res.Msg = msgTooFar
		return res
	}
	seen := map[int]bool{}
	for _, s := range slots {
		if s < 0 || s >= bagCapacity(e) || seen[s] || slotEmpty(e.Inv[s]) {
			res.Msg = msgBadSlot
			return res
		}
		seen[s] = true
	}
	wings1 := classOf(w.catalog(), e.Class).Wings
	for _, s := range slots {
		itTpl, _ := w.itemTpl(e.Inv[s].TplID)
		if wings1 != 0 && e.Inv[s].TplID == wings1 && itTpl.Slot == "wings" {
			return w.tryChaosWings2(e, slots)
		}
	}
	for _, s := range slots {
		if e.Inv[s].TplID == tplLife {
			return w.tryChaosAdd(e, slots)
		}
	}
	return w.tryChaosWings(e, slots)
}

// tryChaosAdd applies the next add:N rank using the shared upgrade rules.
func (w *World) tryChaosAdd(e *Entity, slots []int) proto.ChaosResult {
	res := proto.ChaosResult{}
	lifeSlot, baseSlot := -1, -1
	for _, s := range slots {
		it := e.Inv[s]
		itTpl, _ := w.itemTpl(it.TplID)
		switch {
		case it.TplID == tplLife && lifeSlot < 0:
			lifeSlot = s
		case itTpl.Type == "equip" && itTpl.Slot != "wings" && baseSlot < 0:
			baseSlot = s
		default:
			res.Msg = msgBadMaterial
			return res
		}
	}
	if lifeSlot < 0 || baseSlot < 0 {
		res.Msg = msgBadMaterial
		return res
	}
	item := e.Inv[baseSlot]
	target := upgradeRank(item, "add") + 1
	var rule *UpgradeRule
	for _, r := range w.upgradeRules() {
		if r.Kind == "add" && r.Target == target && r.Jewel == tplLife {
			v := r
			rule = &v
			break
		}
	}
	if rule == nil {
		res.Msg = msgMaxLevel
		return res
	}
	if e.Gold < rule.Gold {
		res.Msg = msgNotEnoughGold
		return res
	}
	res.Rate = rule.Rate
	e.Gold -= rule.Gold
	e.Inv[lifeSlot].Count--
	if e.Inv[lifeSlot].Count <= 0 {
		e.Inv[lifeSlot] = Item{}
	}
	res.OK, res.Msg, res.Success = true, msgOK, w.rollIntn(100) < rule.Rate
	if res.Success {
		e.Inv[baseSlot].Exc = slices.DeleteFunc(slices.Clone(item.Exc), func(s string) bool { return strings.HasPrefix(s, "add:") })
		e.Inv[baseSlot].Exc = append(e.Inv[baseSlot].Exc, upgradeCode("add", rule.Target))
		res.ResultTplID = item.TplID
	}
	return res
}

// tryChaosWings is the original wing recipe: chaos jewel + +4 equip + bless/soul.
func (w *World) tryChaosWings(e *Entity, slots []int) proto.ChaosResult {
	res := proto.ChaosResult{}
	chaosSlot, baseSlot, bless, soul := -1, -1, 0, 0
	for _, s := range slots {
		it := e.Inv[s]
		itTpl, _ := w.itemTpl(it.TplID)
		switch {
		case it.TplID == tplChaos && chaosSlot < 0:
			chaosSlot = s
		case it.TplID == tplBless:
			bless += it.Count
		case it.TplID == tplSoul:
			soul += it.Count
		case itTpl.Type == "equip" && itTpl.Slot != "wings" && baseSlot < 0:
			baseSlot = s
		default:
			res.Msg = msgBadMaterial
			return res
		}
	}
	if chaosSlot < 0 {
		res.Msg = msgNoChaosItem
		return res
	}
	if baseSlot < 0 || e.Inv[baseSlot].Level < chaosMinLevel {
		res.Msg = msgNoBaseItem
		return res
	}
	if e.Gold < chaosGold {
		res.Msg = msgNotEnoughGold
		return res
	}
	wings := classOf(w.catalog(), e.Class).Wings
	if _, known := w.itemTpl(wings); wings == 0 || !known {
		res.Msg = msgClassMismatch
		return res
	}
	rate := chaosBasePct + 5*e.Inv[baseSlot].Level + 5*bless + 4*soul
	if rate > chaosCapPct {
		rate = chaosCapPct
	}
	res.Rate = rate
	e.Gold -= chaosGold
	baseLuck := e.Inv[baseSlot].Luck
	for _, s := range slots {
		if s == chaosSlot {
			e.Inv[s].Count--
			if e.Inv[s].Count > 0 {
				continue
			}
		}
		e.Inv[s] = Item{}
	}
	res.OK, res.Msg = true, msgOK
	if w.rollIntn(100) >= rate {
		return res
	}
	// The base item's cell was freed above, so the wings always fit.
	// Luck was captured before the materials were consumed.
	it := Item{TplID: wings, Count: 1, Luck: baseLuck}
	e.Inv[firstEmpty(bagItems(e))] = it
	e.collectItem(it.TplID)
	res.Success, res.ResultTplID = true, wings
	if w.content != nil {
		w.announce(fmt.Sprintf("「%s」在混沌合成中获得了 %s！", e.Name, w.content.Items[wings].Name), "drop")
	}
	return res
}

// tryChaosWings2 upgrades class gen-1 wings using upgrades.yaml recipes kind=wings2.
func (w *World) tryChaosWings2(e *Entity, slots []int) proto.ChaosResult {
	res := proto.ChaosResult{}
	recipe, ok := w.chaosRecipe("wings2")
	if !ok {
		res.Msg = msgBadMaterial
		return res
	}
	cl := classOf(w.catalog(), e.Class)
	if cl.Wings == 0 || cl.Wings2 == 0 {
		res.Msg = msgClassMismatch
		return res
	}
	if _, known := w.itemTpl(cl.Wings2); !known {
		res.Msg = msgClassMismatch
		return res
	}
	jewelSlot, wingSlot, excSlot := -1, -1, -1
	for _, s := range slots {
		it := e.Inv[s]
		itTpl, _ := w.itemTpl(it.TplID)
		switch {
		case it.TplID == recipe.Jewel && jewelSlot < 0:
			jewelSlot = s
		case it.TplID == cl.Wings && itTpl.Slot == "wings" && wingSlot < 0:
			wingSlot = s
		case itTpl.Type == "equip" && itTpl.Slot != "wings" && isExcellentGear(it) && excSlot < 0:
			excSlot = s
		default:
			res.Msg = msgBadMaterial
			return res
		}
	}
	if jewelSlot < 0 || wingSlot < 0 || excSlot < 0 {
		res.Msg = msgBadMaterial
		return res
	}
	if e.Gold < recipe.Gold {
		res.Msg = msgNotEnoughGold
		return res
	}
	res.Rate = recipe.Rate
	success := w.rollIntn(100) < recipe.Rate
	res.OK, res.Msg = true, msgOK
	if success {
		e.Gold -= recipe.Gold
		wingLuck := e.Inv[wingSlot].Luck
		e.Inv[jewelSlot].Count--
		if e.Inv[jewelSlot].Count <= 0 {
			e.Inv[jewelSlot] = Item{}
		}
		e.Inv[wingSlot] = Item{}
		e.Inv[excSlot] = Item{}
		slot := firstEmpty(bagItems(e))
		if slot < 0 {
			// Materials already freed a cell (wing or excellent); should fit.
			slot = firstEmpty(bagItems(e))
		}
		// Luck was captured before the wing was consumed.
		it := Item{TplID: cl.Wings2, Count: 1, Luck: wingLuck}
		e.Inv[slot] = it
		e.collectItem(it.TplID)
		res.Success, res.ResultTplID = true, cl.Wings2
		if w.content != nil {
			w.announce(fmt.Sprintf("「%s」在混沌合成中获得了 %s！", e.Name, w.content.Items[cl.Wings2].Name), "drop")
		}
		return res
	}
	if recipe.FailConsumeGold {
		e.Gold -= recipe.Gold
	}
	if recipe.FailConsumeJewel {
		e.Inv[jewelSlot].Count--
		if e.Inv[jewelSlot].Count <= 0 {
			e.Inv[jewelSlot] = Item{}
		}
	}
	if recipe.FailConsumeExcellent {
		e.Inv[excSlot] = Item{}
	}
	if recipe.FailConsumeWing {
		e.Inv[wingSlot] = Item{}
	}
	return res
}
