package game

import (
	"fmt"
	"testing"
	"time"
)

func TestDashCleaveHitsNearbyMonsters(t *testing.T) {
	w := newCombatWorld(t)
	w.content = loadTestContent(t)
	callWorld(t, w, func(w *World) error {
		hero := &Entity{ID: 1, Kind: "player", X: 32, Y: 32, Facing: Point{X: 1, Y: 0}, SpawnIdx: -1}
		initPlayer(hero)
		hero.Str = 40
		w.recompute(hero, true)
		mob := &Entity{ID: 2, Kind: "monster", TplID: 1, X: 35, Y: 33, HP: 50, MaxHP: 50, Def: 0, SpawnIdx: -1}
		w.entities[hero.ID] = hero
		w.grid.Add(hero.ID, hero.X, hero.Y)
		w.entities[mob.ID] = mob
		w.grid.Add(mob.ID, mob.X, mob.Y)

		ok, msg, _, _ := w.tryAttack(hero, 0, 1, time.Now())
		if !ok || msg != msgOK || hero.X != 35 {
			return fmt.Errorf("dash ok=%v msg=%s x=%d", ok, msg, hero.X)
		}
		if mob.HP >= 50 {
			return fmt.Errorf("expected dash cleave to damage monster near landing, hp=%d", mob.HP)
		}
		return nil
	})
}

func TestWeaponSpeedShortensBasicAttackCD(t *testing.T) {
	w := newCombatWorld(t)
	w.content = loadTestContent(t)
	callWorld(t, w, func(w *World) error {
		hero := &Entity{ID: 1, Kind: "player", X: 32, Y: 32, SpawnIdx: -1}
		initPlayer(hero)
		hero.Equip["weapon"] = Item{TplID: 2, Count: 1} // 短剑 speed=20 => 600 - 100 = 500ms
		w.recompute(hero, true)
		mob := &Entity{ID: 2, Kind: "monster", TplID: 1, X: 33, Y: 32, HP: 100, MaxHP: 100, SpawnIdx: -1}
		w.entities[hero.ID] = hero
		w.grid.Add(hero.ID, hero.X, hero.Y)
		w.entities[mob.ID] = mob
		w.grid.Add(mob.ID, mob.X, mob.Y)

		now := time.Unix(1_700_000_000, 0)
		if ok, msg, _, _ := w.tryAttack(hero, mob.ID, 0, now); !ok {
			return fmt.Errorf("first hit failed: %s", msg)
		}
		if ok, msg, _, _ := w.tryAttack(hero, mob.ID, 0, now.Add(500*time.Millisecond)); !ok {
			return fmt.Errorf("expected 500ms follow-up with speed=20 weapon, got: %s", msg)
		}
		return nil
	})
}

func TestOutOfCombatRapidRegen(t *testing.T) {
	w := newCombatWorld(t)
	callWorld(t, w, func(w *World) error {
		idleOutOfCombat := &Entity{
			ID:           1,
			Kind:         "player",
			HP:           50,
			MaxHP:        200,
			MP:           10,
			MaxMP:        100,
			LastCombatAt: time.Now().Add(-5 * time.Second),
		}
		inCombat := &Entity{
			ID:           2,
			Kind:         "player",
			HP:           50,
			MaxHP:        200,
			MP:           10,
			MaxMP:        100,
			LastCombatAt: time.Now().Add(-1 * time.Second),
		}
		w.entities[1] = idleOutOfCombat
		w.entities[2] = inCombat
		w.tickRegen(1.0)
		if idleOutOfCombat.HP < 60 || idleOutOfCombat.MP < 18 {
			return fmt.Errorf("expected rapid ooc regen, got hp=%d mp=%d", idleOutOfCombat.HP, idleOutOfCombat.MP)
		}
		if inCombat.HP != 51 || inCombat.MP != 12 {
			return fmt.Errorf("expected normal in-combat regen (51/12), got hp=%d mp=%d", inCombat.HP, inCombat.MP)
		}
		return nil
	})
}

func TestMageAndElfSetsGrantBonuses(t *testing.T) {
	w := newCombatWorld(t)
	w.content = loadTestContent(t)
	callWorld(t, w, func(w *World) error {
		mage := &Entity{ID: 1, Kind: "player", Class: classMage, X: 32, Y: 32}
		initPlayer(mage)
		mage.Class = classMage
		applyClassBase(w.content, mage)
		mage.Ene = 60
		w.recompute(mage, true)
		baseMatk, baseDef := mage.Matk, mage.Def

		mage.Equip["helmet"] = Item{TplID: 40, Count: 1} // matk +3, def +6
		mage.Equip["armor"] = Item{TplID: 41, Count: 1}  // matk +5, def +11
		w.recompute(mage, true)
		// 2pc set bonus: matk +6, def +4
		wantMatk2 := baseMatk + 3 + 5 + 6
		wantDef2 := baseDef + 6 + 11 + 4
		if mage.Matk != wantMatk2 || mage.Def != wantDef2 {
			return fmt.Errorf("mage 2pc matk=%d(want %d) def=%d(want %d)", mage.Matk, wantMatk2, mage.Def, wantDef2)
		}

		elf := &Entity{ID: 2, Kind: "player", Class: classTaoist, X: 32, Y: 32}
		initPlayer(elf)
		elf.Class = classTaoist
		applyClassBase(w.content, elf)
		elf.Agi = 60
		w.recompute(elf, true)
		baseAtk, baseElfDef := elf.Atk, elf.Def

		elf.Equip["helmet"] = Item{TplID: 45, Count: 1} // atk +2, def +7
		elf.Equip["armor"] = Item{TplID: 46, Count: 1}  // atk +4, def +13
		w.recompute(elf, true)
		// 2pc set bonus: atk +6, def +5
		wantAtk2 := baseAtk + 2 + 4 + 6
		wantElfDef2 := baseElfDef + 7 + 13 + 5
		if elf.Atk != wantAtk2 || elf.Def != wantElfDef2 {
			return fmt.Errorf("elf 2pc atk=%d(want %d) def=%d(want %d)", elf.Atk, wantAtk2, elf.Def, wantElfDef2)
		}
		return nil
	})
}

func TestMagicCritDealsBonusDamage(t *testing.T) {
	w := newCombatWorld(t)
	w.content = loadTestContent(t)
	callWorld(t, w, func(w *World) error {
		w.rnd = alwaysLow
		mage := &Entity{ID: 1, Kind: "player", Class: classMage, Level: 10, X: 32, Y: 32, SpawnIdx: -1}
		initPlayer(mage)
		mage.Class = classMage
		mage.Ene = 80
		mage.MP = 200
		mage.SkillLevel = map[int]int{201: 1}
		// Equip two lucky pieces so crit stacks and triggers under alwaysLowRand.
		mage.Equip["weapon"] = Item{TplID: 6, Count: 1, Luck: true}
		mage.Equip["armor"] = Item{TplID: 41, Count: 1, Luck: true}
		w.recompute(mage, true)
		if mage.Gear.Luck < 2 {
			return fmt.Errorf("expected Luck>=2, got %d", mage.Gear.Luck)
		}

		mob := &Entity{ID: 2, Kind: "monster", TplID: 1, X: 34, Y: 32, HP: 500, MaxHP: 500, Mdef: 0, SpawnIdx: -1}
		w.entities[mage.ID] = mage
		w.grid.Add(mage.ID, mage.X, mage.Y)
		w.entities[mob.ID] = mob
		w.grid.Add(mob.ID, mob.X, mob.Y)

		base := magicDamage(mage.Matk, 1.8, 0)
		ok, msg, crit, _ := w.tryAttack(mage, mob.ID, 201, time.Now())
		if !ok || msg != msgOK || !crit {
			return fmt.Errorf("expected magic crit ok=%v msg=%s crit=%v", ok, msg, crit)
		}
		dealt := 500 - mob.HP
		if dealt <= base {
			return fmt.Errorf("expected magic crit damage > base %d, got %d", base, dealt)
		}
		return nil
	})
}

func TestDashPassesThroughMonsters(t *testing.T) {
	w := newCombatWorld(t)
	w.content = loadTestContent(t)
	callWorld(t, w, func(w *World) error {
		hero := &Entity{ID: 1, Kind: "player", X: 32, Y: 32, Facing: Point{X: 1, Y: 0}, SpawnIdx: -1}
		initPlayer(hero)
		hero.Str = 40
		w.recompute(hero, true)

		mob1 := &Entity{ID: 2, Kind: "monster", TplID: 1, X: 33, Y: 32, HP: 50, MaxHP: 50, Def: 0, SpawnIdx: -1}
		mob2 := &Entity{ID: 3, Kind: "monster", TplID: 1, X: 34, Y: 32, HP: 50, MaxHP: 50, Def: 0, SpawnIdx: -1}
		w.entities[hero.ID] = hero
		w.grid.Add(hero.ID, hero.X, hero.Y)
		w.entities[mob1.ID] = mob1
		w.grid.Add(mob1.ID, mob1.X, mob1.Y)
		w.entities[mob2.ID] = mob2
		w.grid.Add(mob2.ID, mob2.X, mob2.Y)

		ok, msg, _, _ := w.tryAttack(hero, 0, 1, time.Now())
		if !ok || msg != msgOK || hero.X != 35 || hero.Y != 32 {
			return fmt.Errorf("expected dash over monsters to x=35, got ok=%v msg=%s pos=(%d,%d)", ok, msg, hero.X, hero.Y)
		}
		if mob1.HP >= 50 || mob2.HP >= 50 {
			return fmt.Errorf("expected dash cleave to hit both traversed monsters: hp1=%d hp2=%d", mob1.HP, mob2.HP)
		}
		return nil
	})
}

func TestKillStreakBoostsExpAndSustain(t *testing.T) {
	w := newCombatWorld(t)
	w.content = loadTestContent(t)
	callWorld(t, w, func(w *World) error {
		hero := &Entity{ID: 1, Kind: "player", Class: classWarrior, X: 32, Y: 32, SpawnIdx: -1}
		initPlayer(hero)
		hero.Level = 10
		w.recompute(hero, true)
		hero.HP = hero.MaxHP / 2
		hero.MP = hero.MaxMP / 2
		hero.Exp = 0

		m1 := &Entity{ID: 2, Kind: "monster", TplID: 4, X: 33, Y: 32, HP: 1, MaxHP: 70, SpawnIdx: -1}
		m2 := &Entity{ID: 3, Kind: "monster", TplID: 4, X: 33, Y: 33, HP: 1, MaxHP: 70, SpawnIdx: -1}
		w.entities[hero.ID] = hero
		w.entities[m1.ID] = m1
		w.entities[m2.ID] = m2
		w.grid.Add(hero.ID, hero.X, hero.Y)
		w.grid.Add(m1.ID, m1.X, m1.Y)
		w.grid.Add(m2.ID, m2.X, m2.Y)

		now := time.Now()
		baseExp := w.content.Monsters[4].Exp
		w.killMonster(m1, hero, now)
		if hero.KillStreak != 1 || hero.Exp != baseExp {
			return fmt.Errorf("first kill expected streak=1 exp=%d, got streak=%d exp=%d", baseExp, hero.KillStreak, hero.Exp)
		}
		hpAfter1 := hero.HP
		w.killMonster(m2, hero, now.Add(2*time.Second))
		if hero.KillStreak != 2 || hero.Exp <= baseExp*2 {
			return fmt.Errorf("streak 2 expected bonus exp > %d, got streak=%d exp=%d", baseExp*2, hero.KillStreak, hero.Exp)
		}
		if hero.HP <= hpAfter1 {
			return fmt.Errorf("expected streak 2 sustain HP > %d, got %d", hpAfter1, hero.HP)
		}
		return nil
	})
}

func TestRangedClassesBasicAttackRangeAndMagicBolt(t *testing.T) {
	w := newCombatWorld(t)
	w.content = loadTestContent(t)
	callWorld(t, w, func(w *World) error {
		now := time.Now()
		target := &Entity{ID: 99, Kind: "monster", TplID: 1, X: 37, Y: 32, HP: 100, MaxHP: 100, Def: 0, Mdef: 0, SpawnIdx: -1}
		w.entities[target.ID] = target
		w.grid.Add(target.ID, target.X, target.Y)

		// Elf at distance 5 hits; distance 6 is out of range.
		elf := &Entity{ID: 1, Kind: "player", Class: classTaoist, X: 32, Y: 32, SpawnIdx: -1}
		initPlayer(elf)
		elf.Class = classTaoist
		applyClassBase(w.content, elf)
		w.recompute(elf, true)
		w.entities[elf.ID] = elf
		w.grid.Add(elf.ID, elf.X, elf.Y)

		if ok, msg, _, _ := w.tryAttack(elf, target.ID, 0, now); !ok || msg != msgOK || target.HP >= 100 {
			return fmt.Errorf("elf ranged basic attack at dist 5 failed: ok=%v msg=%s hp=%d", ok, msg, target.HP)
		}
		target.X = 38
		w.grid.Move(target.ID, 38, 32)
		if ok, msg, _, _ := w.tryAttack(elf, target.ID, 0, now.Add(time.Second)); ok || msg != msgOutOfRange {
			return fmt.Errorf("elf at dist 6 should fail out of range: ok=%v msg=%s", ok, msg)
		}

		// Mage at distance 5 casts an arcane bolt scaling with Matk.
		mage := &Entity{ID: 2, Kind: "player", Class: classMage, X: 33, Y: 32, SpawnIdx: -1}
		initPlayer(mage)
		mage.Class = classMage
		applyClassBase(w.content, mage)
		w.recompute(mage, true)
		mage.Matk = 30
		mage.Atk = 1
		mage.DmgMin = 1
		w.entities[mage.ID] = mage
		w.grid.Add(mage.ID, mage.X, mage.Y)
		hpBefore := target.HP
		if ok, msg, _, _ := w.tryAttack(mage, target.ID, 0, now.Add(2*time.Second)); !ok || msg != msgOK || hpBefore-target.HP < 25 {
			return fmt.Errorf("mage ranged magic bolt expected >=25 dmg from Matk=30: ok=%v msg=%s dmg=%d", ok, msg, hpBefore-target.HP)
		}

		// Warrior still requires melee range 1.
		knight := &Entity{ID: 3, Kind: "player", Class: classWarrior, X: 36, Y: 32, SpawnIdx: -1}
		initPlayer(knight)
		w.entities[knight.ID] = knight
		w.grid.Add(knight.ID, knight.X, knight.Y)
		if ok, msg, _, _ := w.tryAttack(knight, target.ID, 0, now.Add(3*time.Second)); ok || msg != msgOutOfRange {
			return fmt.Errorf("warrior at dist 2 should fail out of range: ok=%v msg=%s", ok, msg)
		}
		return nil
	})
}

func TestSafeZoneBlocksMonstersAndSpawnsCityGuards(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		w.safe = [][4]int{{39, 44, 60, 65}}
		guards := 0
		var southGuard *Entity
		for _, e := range w.entities {
			if e != nil && e.Kind == "guard" {
				guards++
				if e.X == 49 && e.Y == 63 {
					southGuard = e
				}
			}
			if e != nil && e.Kind == "monster" && w.inSafeZone(e.X, e.Y) {
				return fmt.Errorf("monster %d (%s) spawned inside safe zone at (%d,%d)", e.ID, e.Name, e.X, e.Y)
			}
		}
		if guards != 5 || southGuard == nil {
			return fmt.Errorf("expected 5 Lorencia gate guards including south (49,63), got %d", guards)
		}

		// Player inside Lorencia safe zone must never be aggroed or stepped on by an outside monster.
		safeHero := &Entity{ID: 88001, Kind: "player", X: 50, Y: 64, HP: 180, MaxHP: 180}
		initPlayer(safeHero)
		w.entities[safeHero.ID] = safeHero
		w.grid.Add(safeHero.ID, safeHero.X, safeHero.Y)

		spider := findAt(w, 1, 50, 68)
		if spider == nil {
			return fmt.Errorf("expected pinned south spider at (50,68)")
		}
		now := time.Unix(1_700_000_000, 0)
		w.tickMonster(spider, now)
		if spider.TargetID == safeHero.ID {
			return fmt.Errorf("monster aggroed player inside safe zone")
		}
		if w.canStep(50, 66, 50, 65) {
			return fmt.Errorf("monster canStep allowed entry into safe zone tile (50,65)")
		}

		// Even if already chasing a player who steps into the safe zone, monster must disengage and return.
		spider.X = 50
		spider.Y = 66
		w.grid.Move(spider.ID, 50, 66)
		spider.TargetID = safeHero.ID
		spider.AI = aiChase
		w.tickMonster(spider, now.Add(time.Second))
		if spider.TargetID != 0 || spider.AI != aiReturn {
			return fmt.Errorf("expected monster to disengage player inside safe zone, target=%d ai=%d", spider.TargetID, spider.AI)
		}

		// Newbie fighting starter spider right outside south gate (50,66) must NOT have kill/EXP stolen by gate guards.
		wildHero := &Entity{ID: 88003, Kind: "player", X: 50, Y: 67, HP: 180, MaxHP: 180}
		initPlayer(wildHero)
		w.entities[wildHero.ID] = wildHero
		w.grid.Add(wildHero.ID, wildHero.X, wildHero.Y)
		spider.X = 50
		spider.Y = 66
		w.grid.Move(spider.ID, 50, 66)
		spider.TargetID = wildHero.ID
		spider.AI = aiChase
		w.tickGuards(now.Add(2 * time.Second))
		if spider.HP != spider.MaxHP {
			return fmt.Errorf("expected gate guard not to steal newbie spider fighting player at (50,66), hp=%d/%d", spider.HP, spider.MaxHP)
		}

		// Gate guards strike unengaged intruders inside the safe zone perimeter (e.g. (49,65)), while leaving (50,68) alone.
		spider.X = 50
		spider.Y = 68
		spider.TargetID = 0
		spider.AI = aiIdle
		w.grid.Move(spider.ID, 50, 68)
		encroacher := &Entity{ID: 88002, Kind: "monster", TplID: 1, Name: "入侵蜘蛛", X: 49, Y: 65, HomeX: 49, HomeY: 65, HP: 30, MaxHP: 30, Atk: 7, SpawnIdx: -1}
		w.entities[encroacher.ID] = encroacher
		w.grid.Add(encroacher.ID, encroacher.X, encroacher.Y)
		hpBefore := encroacher.HP
		w.tickGuard(southGuard, now.Add(4*time.Second))
		if encroacher.HP >= hpBefore {
			return fmt.Errorf("expected south gate guard to strike safe-zone intruder at (49,65), hp=%d/%d", encroacher.HP, hpBefore)
		}
		if !w.inSafeZone(southGuard.X, southGuard.Y) {
			return fmt.Errorf("expected gate guard to remain inside safe zone, at (%d,%d)", southGuard.X, southGuard.Y)
		}
		if spider.HP != spider.MaxHP {
			return fmt.Errorf("expected outer spawn spider at (50,68) not to be spawn-camped by gate guard, hp=%d/%d", spider.HP, spider.MaxHP)
		}
		return nil
	})
}
