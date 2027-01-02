package game

import (
	"fmt"
	"mirserver/internal/proto"
	"slices"
	"strconv"
	"strings"
)

// UpgradeRule is shared by YAML, admin CRUD and the public catalog. ID is the
// target level for enhance/add, or socket position. Metadata codes intentionally
// use the existing persisted option list, preserving every inventory transfer.
type UpgradeRule struct {
	ID        int    `yaml:"id" json:"id"`
	Kind      string `yaml:"kind" json:"kind"`
	Target    int    `yaml:"target" json:"target"`
	Jewel     int    `yaml:"jewel" json:"jewel"`
	Rate      int    `yaml:"rate" json:"rate"`
	FailLevel int    `yaml:"failLevel" json:"failLevel"`
	Gold      int    `yaml:"gold" json:"gold"`
	Bonus     int    `yaml:"bonus" json:"bonus"`
}

func validateUpgrade(r UpgradeRule, items map[int]ItemTpl) error {
	switch r.Kind {
	case "enhance", "add", "socket", "unsocket":
	default:
		return fmt.Errorf("invalid upgrade rule %d", r.ID)
	}
	if r.ID <= 0 || r.Target < 1 || r.Rate < 0 || r.Rate > 100 || r.FailLevel < 0 || r.Gold < 0 || r.Bonus < 0 {
		return fmt.Errorf("invalid upgrade rule %d", r.ID)
	}
	switch r.Kind {
	case "enhance":
		if r.Target > maxEnhance || r.FailLevel >= r.Target {
			return fmt.Errorf("upgrade target out of range %d", r.ID)
		}
	case "add":
		if r.Target > 7 || r.FailLevel >= r.Target {
			return fmt.Errorf("upgrade target out of range %d", r.ID)
		}
	case "socket", "unsocket":
		if r.Target > 5 {
			return fmt.Errorf("upgrade target out of range %d", r.ID)
		}
		if r.Kind == "socket" && r.FailLevel >= r.Target {
			return fmt.Errorf("upgrade target out of range %d", r.ID)
		}
	}
	if it, ok := items[r.Jewel]; !ok || it.Type != "jewel" {
		return fmt.Errorf("upgrade %d unknown jewel", r.ID)
	}
	return nil
}

// ChaosRecipe is a chaos-machine recipe row from upgrades.yaml recipes:.
// Kind wings2 consumes class gen-1 wings + one excellent equip + jewel.
type ChaosRecipe struct {
	ID                   int    `yaml:"id" json:"id"`
	Kind                 string `yaml:"kind" json:"kind"`
	Jewel                int    `yaml:"jewel" json:"jewel"`
	Rate                 int    `yaml:"rate" json:"rate"`
	Gold                 int    `yaml:"gold" json:"gold"`
	FailConsumeJewel     bool   `yaml:"failConsumeJewel" json:"failConsumeJewel"`
	FailConsumeExcellent bool   `yaml:"failConsumeExcellent" json:"failConsumeExcellent"`
	FailConsumeWing      bool   `yaml:"failConsumeWing" json:"failConsumeWing"`
	FailConsumeGold      bool   `yaml:"failConsumeGold" json:"failConsumeGold"`
}

func validateRecipe(r ChaosRecipe, items map[int]ItemTpl) error {
	if r.ID <= 0 || r.Kind != "wings2" || r.Rate < 0 || r.Rate > 100 || r.Gold < 0 {
		return fmt.Errorf("invalid recipe %d", r.ID)
	}
	if it, ok := items[r.Jewel]; !ok || it.Type != "jewel" {
		return fmt.Errorf("recipe %d unknown jewel", r.ID)
	}
	return nil
}

func (w *World) chaosRecipe(kind string) (ChaosRecipe, bool) {
	if c := w.catalog(); c != nil {
		for _, r := range c.Recipes {
			if r.Kind == kind {
				return r, true
			}
		}
	}
	return ChaosRecipe{}, false
}

// isExcellentGear reports whether an equip carries at least one classic
// excellent option (add/socket metadata alone does not count).
func isExcellentGear(it Item) bool {
	for _, code := range it.Exc {
		if slices.Contains(weaponExc, code) || slices.Contains(armorExc, code) {
			return true
		}
	}
	return false
}

func upgradeCode(kind string, target int) string { return kind + ":" + strconv.Itoa(target) }
func upgradeRank(it Item, kind string) int {
	rank := 0
	for _, code := range it.Exc {
		if s, ok := strings.CutPrefix(code, kind+":"); ok {
			n, _ := strconv.Atoi(s)
			rank = max(rank, n)
		}
	}
	return rank
}
func (w *World) upgradeRules() map[int]UpgradeRule {
	if c := w.catalog(); c != nil {
		return c.Upgrades
	}
	return nil
}

// upgradeBonus is the flat add+socket contribution for one piece. Callers in
// gearTotals apply it after enhance and before set bonuses.
func (w *World) upgradeBonus(it Item) int {
	return w.addBonus(it) + w.socketBonus(it)
}

func (w *World) addBonus(it Item) int {
	rank := upgradeRank(it, "add")
	if rank == 0 {
		return 0
	}
	for _, r := range w.upgradeRules() {
		if r.Kind == "add" && r.Target == rank {
			return r.Bonus
		}
	}
	return 0
}

func (w *World) socketBonus(it Item) int {
	total := 0
	for _, r := range w.upgradeRules() {
		if r.Kind == "socket" && slices.Contains(it.Exc, upgradeCode("socket", r.Target)) {
			total += r.Bonus
		}
	}
	return total
}

func (w *World) setRules() map[int]SetRule {
	if c := w.catalog(); c != nil {
		return c.Sets
	}
	return nil
}

// setBonus sums every configured tier whose piece count is met. Multiple
// tiers stack (2-piece and 4-piece both apply when wearing 4+).
func (w *World) setBonus(e *Entity) (total SetBonusTier) {
	if e == nil {
		return total
	}
	for id, n := range w.wornSetCounts(e) {
		for _, b := range w.setRules()[id].Bonuses {
			if n >= b.Count {
				total.Atk += b.Atk
				total.Matk += b.Matk
				total.Def += b.Def
				total.HP += b.HP
				total.CritPct += b.CritPct
				total.ExpPct += b.ExpPct
			}
		}
	}
	return total
}

func (w *World) wornSetCounts(e *Entity) map[int]int {
	counts := map[int]int{}
	for slot, it := range e.Equip {
		tpl, ok := w.itemTpl(it.TplID)
		if !ok || tpl.SetID == 0 || tpl.Slot != slot || !w.catalog().allowsClass(tpl.Classes, e.Class) {
			continue
		}
		counts[tpl.SetID]++
	}
	return counts
}
func (w *World) validUpgradeCode(tpl ItemTpl, code string) bool {
	if tpl.Type != "equip" || tpl.Slot == "wings" {
		return false
	}
	for _, r := range w.upgradeRules() {
		if r.Kind == "enhance" || r.Kind == "unsocket" {
			continue
		}
		if code == upgradeCode(r.Kind, r.Target) {
			return true
		}
	}
	return false
}

// tryUnsocket clears one filled socket:N from bag gear. Socket 0 means the
// highest filled hole; 1..5 targets that hole if present. Accepted attempts
// spend gold + the configured jewel even when the roll fails.
func (w *World) tryUnsocket(e *Entity, itemSlot, jewelSlot, socket int) proto.UnsocketResult {
	res := proto.UnsocketResult{ItemSlot: itemSlot, Socket: socket}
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
	case socket < 0 || socket > 5:
		res.Msg = msgBadSlot
		return res
	}
	item := e.Inv[itemSlot]
	tpl, ok := w.itemTpl(item.TplID)
	if slotEmpty(item) || !ok || tpl.Type != "equip" || tpl.Slot == "wings" {
		res.Msg = msgNotEquip
		return res
	}
	target := socket
	if target == 0 {
		target = upgradeRank(item, "socket")
	}
	if target < 1 || !slices.Contains(item.Exc, upgradeCode("socket", target)) {
		res.Msg = msgNoSocket
		return res
	}
	res.Socket = target
	var rule *UpgradeRule
	for _, r := range w.upgradeRules() {
		if r.Kind == "unsocket" && r.Target == target {
			v := r
			rule = &v
			break
		}
	}
	if rule == nil {
		res.Msg = msgNotJewel
		return res
	}
	jewel := e.Inv[jewelSlot]
	if slotEmpty(jewel) || jewel.TplID != rule.Jewel {
		res.Msg = msgNotJewel
		return res
	}
	if e.Gold < rule.Gold {
		res.Msg = msgNotEnoughGold
		return res
	}
	e.Gold -= rule.Gold
	e.Inv[jewelSlot].Count--
	if e.Inv[jewelSlot].Count <= 0 {
		e.Inv[jewelSlot] = Item{}
	}
	res.OK, res.Msg, res.Success = true, msgOK, w.rollIntn(100) < rule.Rate
	if res.Success {
		code := upgradeCode("socket", target)
		e.Inv[itemSlot].Exc = slices.DeleteFunc(slices.Clone(item.Exc), func(s string) bool { return s == code })
	}
	return res
}

// applyUpgrade validates everything before spending; OK includes failed rolls.
func (w *World) applyUpgrade(e *Entity, itemSlot, jewelSlot int, charm bool) proto.EnhanceResult {
	item, jewel := e.Inv[itemSlot], e.Inv[jewelSlot]
	res := proto.EnhanceResult{ItemSlot: itemSlot, Level: item.Level}
	if slotEmpty(jewel) {
		res.Msg = msgNotJewel
		return res
	}
	var rule *UpgradeRule
	known := false
	for _, r := range w.upgradeRules() {
		if r.Kind == "unsocket" || r.Jewel != jewel.TplID {
			continue
		}
		known = true
		target := item.Level + 1
		if r.Kind != "enhance" {
			target = upgradeRank(item, r.Kind) + 1
			if tpl, _ := w.itemTpl(item.TplID); tpl.Slot == "wings" {
				continue
			}
		}
		if r.Target == target {
			v := r
			rule = &v
			break
		}
	}
	if rule == nil {
		res.Msg = msgNotJewel
		if known {
			res.Msg = msgMaxLevel
			if item.Level < blessCap {
				res.Msg = msgNeedBless
			} else if jewel.TplID == tplBless {
				res.Msg = msgNeedSoul
			}
		}
		return res
	}
	if e.Gold < rule.Gold {
		res.Msg = msgNotEnoughGold
		return res
	}
	rate := rule.Rate
	p := w.catalog().Pity
	if rule.Kind == "enhance" && p != nil {
		rate = pityRate(p, rate, item.Pity)
	}
	if charm {
		if rule.Kind != "enhance" || p == nil || rate >= 100 || !consumeOne(e, p.Charm) {
			res.Msg = msgNoCharm
			return res
		}
		rate = min(100, rate+p.Boost)
	}
	e.Gold -= rule.Gold
	e.Inv[jewelSlot].Count--
	if e.Inv[jewelSlot].Count <= 0 {
		e.Inv[jewelSlot] = Item{}
	}
	res.OK, res.Msg, res.Success = true, msgOK, w.rollIntn(100) < rate
	if rule.Kind == "enhance" {
		if res.Success {
			e.Inv[itemSlot].Level = rule.Target
			e.Inv[itemSlot].Pity = 0
		} else {
			e.Inv[itemSlot].Level = rule.FailLevel
			if p != nil {
				e.Inv[itemSlot].Pity = min(p.Cap, max(0, item.Pity)+1)
			}
		}
	} else if res.Success {
		if rule.Kind == "add" {
			e.Inv[itemSlot].Exc = slices.DeleteFunc(slices.Clone(item.Exc), func(s string) bool { return strings.HasPrefix(s, "add:") })
		}
		e.Inv[itemSlot].Exc = append(e.Inv[itemSlot].Exc, upgradeCode(rule.Kind, rule.Target))
	}
	res.Level = e.Inv[itemSlot].Level
	return res
}
