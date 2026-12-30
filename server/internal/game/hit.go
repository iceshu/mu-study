package game

// CombatRules holds tunable hit/crit knobs from configs/combat.yaml.
type CombatRules struct {
	HitChanceFloor  float64 `yaml:"hitChanceFloor" json:"hitChanceFloor"`
	CritRatePct     int     `yaml:"critRatePct" json:"critRatePct"`
	LuckDropPct     int     `yaml:"luckDropPct" json:"luckDropPct"`
	LuckDropPctBoss int     `yaml:"luckDropPctBoss" json:"luckDropPctBoss"`
}

func defaultCombatRules() CombatRules {
	return CombatRules{HitChanceFloor: 0.03, CritRatePct: 5, LuckDropPct: 10, LuckDropPctBoss: 20}
}

func (c *Content) combatRules() CombatRules {
	if c == nil {
		return defaultCombatRules()
	}
	r := c.Combat
	if r.HitChanceFloor <= 0 {
		r.HitChanceFloor = 0.03
	}
	if r.CritRatePct < 0 {
		r.CritRatePct = 0
	}
	if r.LuckDropPct < 0 {
		r.LuckDropPct = 0
	}
	if r.LuckDropPctBoss < 0 {
		r.LuckDropPctBoss = 0
	}
	return r
}

// rootClass walks AdvanceFrom to the base class (1 knight / 2 mage / 3 elf).
func (c *Content) rootClass(class int) int {
	if c == nil {
		return class
	}
	for range len(c.Classes) + 1 {
		cl, ok := c.Classes[class]
		if !ok || cl.AdvanceFrom == 0 {
			return class
		}
		class = cl.AdvanceFrom
	}
	return class
}

// getHitChanceTo mirrors OpenMU AttackableExtensions.GetHitChanceTo:
// floor when defenseRate >= attackRate, else 1 - defenseRate/attackRate.
func getHitChanceTo(attackRate, defenseRate, floor float64) float64 {
	if floor <= 0 {
		floor = 0.03
	}
	if attackRate <= 0 {
		return floor
	}
	if defenseRate < attackRate {
		return 1.0 - defenseRate/attackRate
	}
	return floor
}

// Arena mirrors are hostile for targeting, but use character combat rules.
func (e *Entity) characterStats() bool {
	return e.Kind == "player" || (e.Kind == "monster" && e.TplID == arenaTpl)
}

func (w *World) attackRateOf(e *Entity, pvp bool) float64 {
	if e == nil {
		return 0
	}
	if e.Kind == "monster" && !e.characterStats() {
		if w == nil || w.content == nil {
			return 0
		}
		return float64(w.content.Monsters[e.TplID].AttackRate)
	}
	if !e.characterStats() {
		return 0
	}
	agi, str, lv := float64(max(e.Agi, 0)), float64(max(e.Str, 0)), float64(max(e.Level, 1))
	pvm := 5*lv + 1.5*agi + 0.25*str
	if !pvp {
		return pvm
	}
	root := e.Class
	if w != nil && w.content != nil {
		root = w.content.rootClass(e.Class)
	}
	// OpenMU: AttackRatePvp includes AttackRatePvm plus class PvP terms.
	switch root {
	case classMage:
		return pvm + 4*agi + 3*lv
	case 3: // elf
		return pvm + 0.6*agi + 3*lv
	default: // knight line
		return pvm + 4.5*agi + 3*lv
	}
}

func (w *World) defenseRateOf(e *Entity, pvp bool) float64 {
	if e == nil {
		return 0
	}
	if e.Kind == "monster" && !e.characterStats() {
		if w == nil || w.content == nil {
			return 0
		}
		return float64(w.content.Monsters[e.TplID].DefenseRate)
	}
	if !e.characterStats() {
		return 0
	}
	agi, lv := float64(max(e.Agi, 0)), float64(max(e.Level, 1))
	root := e.Class
	if w != nil && w.content != nil {
		root = w.content.rootClass(e.Class)
	}
	var pvm float64
	switch root {
	case 3: // elf
		pvm = 0.25 * agi
	default: // knight / mage: Agi/3
		pvm = agi / 3
	}
	if !pvp {
		return pvm
	}
	switch root {
	case classMage:
		return pvm + 0.25*agi + 2*lv
	case 3:
		return pvm + 0.1*agi + 2*lv
	default:
		return pvm + 0.5*agi + 2*lv
	}
}

// rollHit applies OpenMU hit chance. Zero attack retains the legacy bypass;
// zero defense (static gate/crystal) yields 100% for a positive attack rate.
func (w *World) rollHit(attacker, target *Entity) bool {
	if attacker == nil || target == nil {
		return true
	}
	pvp := attacker.characterStats() && target.characterStats()
	atk := w.attackRateOf(attacker, pvp)
	def := w.defenseRateOf(target, pvp)
	// Preserve the legacy zero-attack fallback; attacking monsters have positive rates.
	if atk <= 0 {
		return true
	}
	floor := 0.03
	if w != nil && w.content != nil {
		floor = w.content.combatRules().HitChanceFloor
	}
	chance := getHitChanceTo(atk, def, floor)
	// alwaysLow Float64==0 → hit; alwaysHigh ≈1 → miss unless chance>=1.
	return w.rollFloat() < chance
}

func (w *World) critRatePct(attacker *Entity) int {
	// Purple gems grant independent points, not extra lucky pieces.
	if attacker == nil || !attacker.characterStats() {
		return 0
	}
	pct := w.content.combatRules().CritRatePct
	if pct <= 0 || attacker.Gear.Luck == 0 {
		return min(100, attacker.Gear.GearCrit)
	}
	if attacker.Gear.Luck > 1 {
		pct += min(20, (attacker.Gear.Luck-1)*3)
	}
	return min(pct+attacker.Gear.GearCrit, 100)
}

func (w *World) rollCrit(attacker *Entity) bool {
	return w.rollCritBonus(attacker, 0)
}

func (w *World) rollCritBonus(attacker *Entity, bonus int) bool {
	pct := w.critRatePct(attacker) + bonus
	if pct <= 0 {
		return false
	}
	// alwaysLow IntN→0 → crit; alwaysHigh → n-1 → no crit when pct<100.
	return w.rollIntn(100) < pct
}

func critPhysicalAmount(dmgMin, atk int, mult float64, def int) int {
	if dmgMin < 1 {
		dmgMin = 1
	}
	if atk < dmgMin {
		atk = dmgMin
	}
	// Lucky/crit: take the top of the roll range, then apply the usual formula.
	return applyDamageFormula(atk, mult, def, 0)
}

func critLegacyAmount(atk int, mult float64, def int) int {
	spread := atk / 4
	if spread < 0 {
		spread = 0
	}
	return applyDamageFormula(atk, mult, def, spread)
}
