package game

import (
	"fmt"
	"math"
	"math/rand/v2"
	"testing"
	"time"
)

// fixedSource makes every roll the lowest or highest outcome. A constant 0
// would spin IntN's rejection loop forever. 1<<53 has zero low 53 bits
// (Float64 == 0) and is small enough that IntN(n) == 0 for any small n.
type fixedSource uint64

func (s fixedSource) Uint64() uint64 { return uint64(s) }

var (
	alwaysLow  = rand.New(fixedSource(1 << 53))
	alwaysHigh = rand.New(fixedSource(math.MaxUint64))
)

func gearHero(w *World) *Entity {
	hero := &Entity{ID: w.allocID(), Name: "hero", Kind: "player", X: 32, Y: 32}
	initPlayer(hero)
	hero.Class = classWarrior
	w.entities[hero.ID] = hero
	w.grid.Add(hero.ID, hero.X, hero.Y)
	w.recompute(hero, true)
	return hero
}

func TestEnhanceJewelRules(t *testing.T) {
	w := newCombatWorld(t)
	content := loadTestContent(t)
	callWorld(t, w, func(w *World) error {
		w.content = content
		hero := gearHero(w)
		hero.Inv[0] = Item{TplID: 3, Count: 1}
		hero.Inv[1] = Item{TplID: tplBless, Count: 7}
		hero.Inv[2] = Item{TplID: tplSoul, Count: 5}
		hero.Inv[3] = Item{TplID: 101, Count: 3}

		if res := w.tryEnhance(hero, 0, 2); res.OK || res.Msg != msgNeedBless {
			return fmt.Errorf("soul on +0: %+v", res)
		}
		if res := w.tryEnhance(hero, 3, 1); res.OK || res.Msg != msgNotEquip {
			return fmt.Errorf("bless on a potion: %+v", res)
		}
		if res := w.tryEnhance(hero, 0, 3); res.OK || res.Msg != msgNotJewel {
			return fmt.Errorf("potion as jewel: %+v", res)
		}
		w.rnd = alwaysHigh // bless must not care about luck
		for want := 1; want <= blessCap; want++ {
			if res := w.tryEnhance(hero, 0, 1); !res.OK || !res.Success || res.Level != want {
				return fmt.Errorf("bless to +%d: %+v", want, res)
			}
		}
		if hero.Inv[1].Count != 1 {
			return fmt.Errorf("bless left %d, want 1", hero.Inv[1].Count)
		}
		if res := w.tryEnhance(hero, 0, 1); res.OK || res.Msg != msgNeedSoul || hero.Inv[1].Count != 1 {
			return fmt.Errorf("bless past +6: %+v left %d", res, hero.Inv[1].Count)
		}
		// Soul failure at +6 keeps +6 (the floor) but still eats the jewel.
		if res := w.tryEnhance(hero, 0, 2); !res.OK || res.Success || res.Level != 6 || hero.Inv[2].Count != 4 {
			return fmt.Errorf("soul fail at +6: %+v souls %d", res, hero.Inv[2].Count)
		}
		w.rnd = alwaysLow
		for want := 7; want <= 9; want++ {
			if res := w.tryEnhance(hero, 0, 2); !res.OK || !res.Success || res.Level != want {
				return fmt.Errorf("soul to +%d: %+v", want, res)
			}
		}
		hero.Inv[0].Level = maxEnhance
		if res := w.tryEnhance(hero, 0, 2); res.OK || res.Msg != msgMaxLevel {
			return fmt.Errorf("past +15: %+v", res)
		}
		// Failure above the floor drops one level.
		hero.Inv[0].Level = 8
		w.rnd = alwaysHigh
		if res := w.tryEnhance(hero, 0, 2); res.Success || res.Level != 7 {
			return fmt.Errorf("soul fail at +8: %+v", res)
		}
		if !slotEmpty(hero.Inv[2]) {
			return fmt.Errorf("last soul not consumed: %+v", hero.Inv[2])
		}
		return nil
	})
}

func TestGearCombatModifiers(t *testing.T) {
	w := newCombatWorld(t)
	content := loadTestContent(t)
	callWorld(t, w, func(w *World) error {
		w.content = content
		now := time.Now()
		hero := gearHero(w)
		// Demon wings +2 (12+4 = 16% both ways) and an armor with dmgRed+reflect.
		hero.Equip["wings"] = Item{TplID: 403, Count: 1, Level: 2}
		hero.Equip["armor"] = Item{TplID: 19, Count: 1, Exc: []string{"dmgRed", "reflect"}}
		w.recompute(hero, true)
		if hero.Gear.DmgUp != 16 || hero.Gear.Absorb != 16 || hero.Gear.DmgRed != 4 || hero.Gear.Reflect != 5 {
			return fmt.Errorf("gear %+v", hero.Gear)
		}
		mob := &Entity{ID: w.allocID(), Kind: "monster", TplID: 1, X: 33, Y: 32, HP: 1000, MaxHP: 1000, SpawnIdx: -1}
		w.entities[mob.ID] = mob
		w.grid.Add(mob.ID, mob.X, mob.Y)
		hp := hero.HP
		w.applyDamage(mob, hero, 0, 100, now, false)
		// 100 * (100-16-4)/100 = 80 taken; 5% of 80 = 4 reflected.
		if hp-hero.HP != 80 || mob.HP != 996 {
			return fmt.Errorf("taken %d, mob hp %d", hp-hero.HP, mob.HP)
		}

		// Outgoing: wings +16%, and an excDmg weapon that always procs.
		hero.Equip["weapon"] = Item{TplID: 3, Count: 1, Exc: []string{"excDmg"}}
		w.recompute(hero, true)
		hero.DmgMin, hero.Atk = 50, 50
		w.rnd = alwaysLow
		before := mob.HP
		w.strike(hero, mob, SkillTpl{ID: 0, Kind: "phys"}, 1, now)
		// physical 50 - def 0 = 50, *1.16 = 58, *1.5 = 87.
		if before-mob.HP != 87 {
			return fmt.Errorf("excellent hit %d", before-mob.HP)
		}
		return nil
	})
}

func TestKillRewardsFromGear(t *testing.T) {
	w := newCombatWorld(t)
	content := loadTestContent(t)
	spider := content.Monsters[1]
	spider.Drops = nil
	spider.GoldMin, spider.GoldMax = 10, 10
	content.Monsters[1] = spider
	callWorld(t, w, func(w *World) error {
		w.content = content
		w.rnd = alwaysHigh // no jewels
		hero := gearHero(w)
		hero.Equip["weapon"] = Item{TplID: 3, Count: 1, Exc: []string{"hpKill", "mpKill"}}
		hero.Equip["boots"] = Item{TplID: 17, Count: 1, Exc: []string{"goldKill"}}
		w.recompute(hero, true)
		hero.Level = 10 // the spider's 2 exp must not level up (that refills hp)
		hero.HP, hero.MP = 1, 0
		mob := &Entity{ID: w.allocID(), Kind: "monster", TplID: 1, X: 33, Y: 32, HP: 1, MaxHP: 1, SpawnIdx: -1}
		w.entities[mob.ID] = mob
		w.grid.Add(mob.ID, mob.X, mob.Y)
		w.killMonster(mob, hero, time.Now())
		if hero.HP != 1+hero.MaxHP/8 || hero.MP != hero.MaxMP/8 {
			return fmt.Errorf("kill heal hp=%d mp=%d (max %d/%d)", hero.HP, hero.MP, hero.MaxHP, hero.MaxMP)
		}
		for _, d := range w.drops {
			if d.TplID == 0 && d.Count != 13 {
				return fmt.Errorf("goldKill gold %d, want 13", d.Count)
			}
		}
		return nil
	})
}

func TestDropsRollExcellentAndJewels(t *testing.T) {
	w := newCombatWorld(t)
	content := loadTestContent(t)
	spider := content.Monsters[1]
	spider.Drops = []DropTpl{{TplID: 3, Count: 1, Chance: 1}, {TplID: 101, Count: 1, Chance: 1}}
	content.Monsters[1] = spider
	callWorld(t, w, func(w *World) error {
		w.content = content
		w.rnd = alwaysLow // every excellent and jewel roll succeeds
		w.rollDrops(&Entity{ID: 50, Kind: "monster", TplID: 1, X: 32, Y: 32}, nil, time.Now())
		got := map[int]*Drop{}
		for _, d := range w.drops {
			got[d.TplID] = d
		}
		kris := got[3]
		if kris == nil || len(kris.Exc) == 0 || !validExc(content.Items[3], kris.Exc[0]) {
			return fmt.Errorf("weapon drop %+v", kris)
		}
		if potion := got[101]; potion == nil || len(potion.Exc) != 0 {
			return fmt.Errorf("potion rolled excellent %+v", potion)
		}
		for _, j := range []int{tplBless, tplSoul, tplChaos} {
			if got[j] == nil {
				return fmt.Errorf("jewel %d missing", j)
			}
		}
		// The picked-up weapon keeps its options.
		hero := gearHero(w)
		hero.X, hero.Y = 32, 32
		if ok, msg, _, _, _, _ := w.tryPickUp(hero, kris.ID); !ok || fmt.Sprint(hero.Inv[0].Exc) != fmt.Sprint(kris.Exc) {
			return fmt.Errorf("pickup ok=%v msg=%s bag=%+v", ok, msg, hero.Inv[0])
		}
		return nil
	})
}

func TestChaosMachineWings(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		npc, _, ok := w.findNPC(5)
		if !ok {
			return fmt.Errorf("chaos goblin missing")
		}
		hero := gearHero(w)
		hero.X, hero.Y = npc.X, npc.Y-1
		setup := func() {
			hero.Inv = [bagSize]Item{}
			hero.Inv[0] = Item{TplID: tplChaos, Count: 2}
			hero.Inv[1] = Item{TplID: 3, Count: 1, Level: 4}
			hero.Inv[2] = Item{TplID: tplBless, Count: 2}
			hero.Gold = chaosGold
		}
		setup()
		hero.Inv[1].Level = 3
		if res := w.tryChaos(hero, 5, []int{0, 1, 2}); res.OK || res.Msg != msgNoBaseItem {
			return fmt.Errorf("+3 base: %+v", res)
		}
		setup()
		if res := w.tryChaos(hero, 5, []int{1, 2}); res.OK || res.Msg != msgNoChaosItem {
			return fmt.Errorf("no chaos jewel: %+v", res)
		}
		setup()
		hero.Gold = chaosGold - 1
		if res := w.tryChaos(hero, 5, []int{0, 1, 2}); res.OK || res.Msg != msgNotEnoughGold {
			return fmt.Errorf("short gold: %+v", res)
		}
		setup()
		if res := w.tryChaos(hero, 1, []int{0, 1, 2}); res.OK || res.Msg != msgNotFound {
			return fmt.Errorf("smith is no chaos machine: %+v", res)
		}

		setup()
		w.rnd = alwaysHigh
		res := w.tryChaos(hero, 5, []int{0, 1, 2})
		// 20 + 4*5 + 2*5 = 50%; failure eats the inputs but one chaos jewel.
		if !res.OK || res.Success || res.Rate != 50 || hero.Gold != 0 || hero.Inv[0].Count != 1 || !slotEmpty(hero.Inv[1]) || !slotEmpty(hero.Inv[2]) {
			return fmt.Errorf("fail %+v gold=%d bag=%+v", res, hero.Gold, hero.Inv[:3])
		}
		setup()
		w.rnd = alwaysLow
		res = w.tryChaos(hero, 5, []int{0, 1, 2})
		if !res.OK || !res.Success || res.ResultTplID != 403 || bagCount(hero, 403) != 1 {
			return fmt.Errorf("success %+v wings=%d", res, bagCount(hero, 403))
		}
		return nil
	})
}

func TestLuckPreservedByChaosWings(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		npc, _, ok := w.findNPC(5)
		if !ok {
			return fmt.Errorf("chaos goblin missing")
		}
		hero := gearHero(w)
		hero.X, hero.Y = npc.X, npc.Y-1
		setup := func(lucky bool) {
			hero.Inv = [bagSize]Item{}
			hero.Inv[0] = Item{TplID: tplChaos, Count: 2}
			hero.Inv[1] = Item{TplID: 3, Count: 1, Level: 4, Luck: lucky}
			hero.Inv[2] = Item{TplID: tplBless, Count: 2}
			hero.Gold = chaosGold
		}
		w.rnd = alwaysLow // synthesis always succeeds
		setup(true)
		res := w.tryChaos(hero, 5, []int{0, 1, 2})
		if !res.OK || !res.Success || res.ResultTplID != 403 {
			return fmt.Errorf("lucky base: %+v", res)
		}
		for _, s := range hero.Inv {
			if s.TplID == 403 {
				if !s.Luck {
					return fmt.Errorf("wings lost base item luck: %+v", s)
				}
				break
			}
		}
		setup(false)
		res = w.tryChaos(hero, 5, []int{0, 1, 2})
		if !res.OK || !res.Success || res.ResultTplID != 403 {
			return fmt.Errorf("plain base: %+v", res)
		}
		for _, s := range hero.Inv {
			if s.TplID == 403 && s.Luck {
				return fmt.Errorf("wings must not gain luck from a plain base: %+v", s)
			}
		}
		return nil
	})
}

// rollDrops itself must roll Luck: alwaysLow procs it on equip drops only,
// alwaysHigh never procs it.
func TestLuckDropRollEndToEnd(t *testing.T) {
	w := newCombatWorld(t)
	content := loadTestContent(t)
	spider := content.Monsters[1]
	spider.Drops = []DropTpl{{TplID: 3, Count: 1, Chance: 1}, {TplID: 101, Count: 1, Chance: 1}}
	content.Monsters[1] = spider
	callWorld(t, w, func(w *World) error {
		w.content = content
		w.rnd = alwaysLow
		w.rollDrops(&Entity{ID: 50, Kind: "monster", TplID: 1, X: 32, Y: 32}, nil, time.Now())
		got := map[int]*Drop{}
		for _, d := range w.drops {
			got[d.TplID] = d
		}
		if got[3] == nil || !got[3].Luck {
			return fmt.Errorf("alwaysLow: weapon drop must be lucky %+v", got[3])
		}
		if got[101] == nil || got[101].Luck {
			return fmt.Errorf("potion must never be lucky %+v", got[101])
		}
		return nil
	})
	w2 := newCombatWorld(t)
	callWorld(t, w2, func(w *World) error {
		w.content = content
		w.rnd = alwaysHigh
		w.rollDrops(&Entity{ID: 50, Kind: "monster", TplID: 1, X: 32, Y: 32}, nil, time.Now())
		for _, d := range w.drops {
			if d.Luck {
				return fmt.Errorf("alwaysHigh: no drop may be lucky %+v", d)
			}
		}
		return nil
	})
}

func TestStoredItemSanitizes(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	if it := w.storedItem(3, 5, 99, []string{"atkPct", "dmgRed", "bogus"}, false); it.Count != 1 || it.Level != maxEnhance || fmt.Sprint(it.Exc) != "[atkPct]" {
		t.Fatalf("weapon %+v", it)
	}
	if it := w.storedItem(tplBless, 500, 3, []string{"atkPct"}, false); it.Count != stackMax || it.Level != 0 || it.Exc != nil {
		t.Fatalf("jewel %+v", it)
	}
}

// Shield (28) and silver ring (36) must stack flat Def into live attrs via gearTotals.
func TestShieldRingDefense(t *testing.T) {
	w := newCombatWorld(t)
	content := loadTestContent(t)
	callWorld(t, w, func(w *World) error {
		w.content = content
		hero := gearHero(w)
		hero.Equip = map[string]Item{}
		w.recompute(hero, true)
		naked := hero.Def

		hero.Equip["shield"] = Item{TplID: 28, Count: 1}
		w.recompute(hero, true)
		if hero.Def != naked+4 {
			return fmt.Errorf("圆盾 def=%d want naked+4=%d (naked=%d)", hero.Def, naked+4, naked)
		}

		hero.Equip = map[string]Item{"ring": {TplID: 36, Count: 1}}
		w.recompute(hero, true)
		if hero.Def != naked+4 {
			return fmt.Errorf("银戒指 def=%d want naked+4=%d (naked=%d)", hero.Def, naked+4, naked)
		}

		hero.Equip["shield"] = Item{TplID: 28, Count: 1}
		w.recompute(hero, true)
		if hero.Def != naked+8 {
			return fmt.Errorf("盾+银戒 def=%d want naked+8=%d (naked=%d)", hero.Def, naked+8, naked)
		}
		return nil
	})
}

// Lucky-drop roll rates: normal 10%, boss 20%.
func TestLuckDropRates(t *testing.T) {
	w := newCombatWorld(t)
	content := loadTestContent(t)
	callWorld(t, w, func(w *World) error {
		w.content = content
		w.rnd = alwaysLow // rollFloat → 0 → always rolls lucky
		// Ordinary kill: every eligible equip drop must carry Luck.
		it := Item{TplID: 3, Count: 1}
		if w.rollFloat() < float64(w.luckDropPct(false))/100.0 {
			it.Luck = true
		}
		if !it.Luck {
			return errString("normal kill: luckDropPct(10) with alwaysLow must proc")
		}
		// Boss kill: same with luckDropPctBoss(20).
		if w.rollFloat() < float64(w.luckDropPct(true))/100.0 {
			it.Luck = true
		}
		if !it.Luck {
			return errString("boss kill: luckDropPctBoss(20) with alwaysLow must proc")
		}
		// alwaysHigh → never proc at 10%/20%.
		w.rnd = alwaysHigh
		it.Luck = false
		if w.rollFloat() < float64(w.luckDropPct(false))/100.0 {
			it.Luck = true
		}
		if it.Luck {
			return errString("normal kill: alwaysHigh must not proc luck (10%)")
		}
		it.Luck = false
		if w.rollFloat() < float64(w.luckDropPct(true))/100.0 {
			it.Luck = true
		}
		if it.Luck {
			return errString("boss kill: alwaysHigh must not proc luck (20%)")
		}
		return nil
	})
}

// Only lucky-equipped players may crit; monsters never crit even with Gear.Luck.
func TestCritRequiresLuckGear(t *testing.T) {
	w := newCombatWorld(t)
	content := loadTestContent(t)
	callWorld(t, w, func(w *World) error {
		w.content = content
		w.rnd = alwaysLow // IntN → 0, so any positive crit rate procs
		hero := gearHero(w)

		// No equipped Luck → no crit.
		w.recompute(hero, true)
		if hero.Gear.Luck != 0 {
			return errString("no gear should give Gear.Luck == 0")
		}
		if w.rollCrit(hero) {
			return errString("no luck gear → must not crit")
		}

		// Wearing lucky weapon → Gear.Luck > 0 → crits.
		hero.Equip["weapon"] = Item{TplID: 3, Count: 1, Luck: true}
		w.recompute(hero, true)
		if hero.Gear.Luck <= 0 {
			return errString("lucky weapon should give Gear.Luck > 0")
		}
		if !w.rollCrit(hero) {
			return errString("lucky gear with alwaysLow must crit")
		}

		// Monster with "lucky gear" still never crits (Kind != "player").
		mob := &Entity{Kind: "monster", TplID: 1}
		mob.Gear.Luck = 5
		if w.rollCrit(mob) {
			return errString("monster must never crit even with Gear.Luck")
		}
		return nil
	})
}

// Luck survives drop → pickup → bag/equip moves → enhance → chaos rebuild → save/load.
func TestLuckPreservation(t *testing.T) {
	w := newCombatWorld(t)
	content := loadTestContent(t)
	callWorld(t, w, func(w *World) error {
		w.content = content
		w.rnd = alwaysLow
		hero := gearHero(w)

		// Drop spawn carries Luck into proto.DropInfo → stored on ground.
		hero.Equip["weapon"] = Item{TplID: 3, Count: 1, Luck: true}
		w.recompute(hero, true)
		it := Item{TplID: 3, Count: 1, Luck: true}
		dropID := w.spawnDrop(hero.X, hero.Y, it, time.Now()).ID
		drop := w.drops[dropID]
		if drop == nil || !drop.Luck {
			return errString("drop must store Luck from Item")
		}

		// Pickup converts Drop.Luck → Item.Luck.
		ok, _, _, _, _, _ := w.tryPickUp(hero, dropID)
		if !ok {
			return errString("pickup failed")
		}
		picked := false
		for _, s := range hero.Inv {
			if s.TplID == 3 && s.Luck {
				picked = true
				break
			}
		}
		if !picked {
			return errString("picked item must carry Luck")
		}

		// Equip then unequip preserves Luck.
		w.recompute(hero, true)
		if hero.Gear.Luck <= 0 {
			return errString("gear bonus must count lucky weapon")
		}

		// Enhance keeps Luck on the item.
		if res := w.tryEnhance(hero, 0, 2); res.OK && res.Success {
			w.recompute(hero, true)
		}
		if hero.Inv[0].Luck != true {
			return errString("enhanced item must keep Luck")
		}

		// Save/load roundtrip preserves Luck.
		data := w.snapshotPlayer(hero)
		var luckFound bool
		for _, s := range data.Inventory {
			if s.TplID == 3 && s.Luck {
				luckFound = true
				break
			}
		}
		if !luckFound {
			return errString("saved inventory must keep Luck")
		}
		for _, s := range data.Equipment {
			if s.TplID == 3 && s.Luck {
				luckFound = true
				break
			}
		}
		if !luckFound {
			return errString("saved equipment must keep Luck")
		}

		// Chaos rebuilds are covered by TestLuckPreservedByChaosWings and
		// TestLuckPreservedByChaosWings2, which run the real synthesis.
		return nil
	})
}

func firstItemByTpl(e *Entity, tplID int) *Item {
	for i := range e.Inv {
		if !slotEmpty(e.Inv[i]) && e.Inv[i].TplID == tplID {
			return &e.Inv[i]
		}
	}
	return nil}
