package game

import (
	"fmt"
	"math"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestClassCurvesAndMagic(t *testing.T) {
	w := &World{}
	knight := &Entity{Kind: "player", Class: classWarrior, Level: 1}
	w.recompute(knight, true)
	if knight.Str != 28 || knight.Agi != 20 || knight.Vit != 25 || knight.Ene != 10 || knight.FreePoints != 0 {
		t.Fatalf("knight attrs %+v", knight)
	}
	if knight.MaxHP != 185 || knight.HP != 185 || knight.MaxMP != 31 || knight.MP != 31 || knight.DmgMin != 3 || knight.Atk != 5 || knight.Def != 5 || knight.Matk != 0 {
		t.Fatalf("knight naked %+v", knight)
	}
	seen := map[int]bool{}
	for i := 0; i < 80; i++ {
		d := physicalDamage(knight.DmgMin, knight.Atk, 1, 0, nil)
		if d < 3 || d > 5 {
			t.Fatalf("knight roll %d", d)
		}
		seen[d] = true
	}
	if len(seen) < 3 {
		t.Fatalf("knight band %v", seen)
	}
	knight.Level = 5
	w.recompute(knight, false)
	if knight.MaxHP != 185 || knight.Atk != 5 || knight.DmgMin != 3 {
		t.Fatal("level must not change the naked curve")
	}
	knight.FreePoints = 1
	if res := w.addStatPoint(knight, "luk"); res.OK || res.Msg != msgBadStat || knight.FreePoints != 1 || knight.Str != 28 {
		t.Fatalf("bad stat %+v pts=%d", res, knight.FreePoints)
	}
	if res := w.addStatPoint(knight, "str"); !res.OK || knight.Str != 29 || knight.FreePoints != 0 || knight.DmgMin != 3 || knight.Atk != 5 {
		t.Fatalf("str point %+v dmg %d-%d", res, knight.DmgMin, knight.Atk)
	}
	if res := w.addStatPoint(knight, "str"); res.OK || res.Msg != msgNoPoints || knight.Str != 29 {
		t.Fatalf("empty pool %+v", res)
	}
	knight.FreePoints = 1
	knight.Str = 29
	w.recompute(knight, true)
	if res := w.addStatPoint(knight, "str"); !res.OK || knight.Str != 30 || knight.DmgMin != 3 || knight.Atk != 6 {
		t.Fatalf("str 30 %+v dmg %d-%d", res, knight.DmgMin, knight.Atk)
	}
	knight.FreePoints = 1
	if res := w.addStatPoint(knight, "vit"); !res.OK || knight.Vit != 26 || knight.MaxHP != 188 || knight.HP != 188 {
		t.Fatalf("vit %+v hp=%d/%d", res, knight.HP, knight.MaxHP)
	}
	knight.Dead = true
	knight.FreePoints = 1
	if res := w.addStatPoint(knight, "agi"); res.OK || res.Msg != msgDead || knight.Agi != 20 {
		t.Fatalf("dead spend %+v", res)
	}

	mage := &Entity{Class: classMage, Level: 1}
	w.recompute(mage, true)
	if mage.MaxHP != 90 || mage.MaxMP != 120 || mage.DmgMin != 2 || mage.Atk != 3 || mage.Def != 4 || mage.Matk != 7 || mage.Mdef != 0 || mage.HP != 90 {
		t.Fatalf("mage l1 %+v", mage)
	}
	mage.Level = 2
	w.recompute(mage, false)
	if mage.MaxHP != 90 || mage.Atk != 3 || mage.Matk != 7 {
		t.Fatal("mage level changed the base")
	}
	elf := &Entity{Class: classTaoist, Level: 1}
	w.recompute(elf, true)
	if elf.Str != 22 || elf.Agi != 25 || elf.Vit != 20 || elf.Ene != 15 || elf.MaxHP != 120 || elf.MaxMP != 46 || elf.DmgMin != 2 || elf.Atk != 4 || elf.Def != 6 || elf.Matk != 3 {
		t.Fatalf("elf l1 %+v", elf)
	}
	if magicDamage(12, effectiveMult(1.8, 1), 0) != 22 {
		t.Fatalf("lightning l1 %d", magicDamage(12, effectiveMult(1.8, 1), 0))
	}
	if magicDamage(12, effectiveMult(1.8, 2), 0) != 28 {
		t.Fatalf("lightning l2 %d", magicDamage(12, effectiveMult(1.8, 2), 0))
	}
	if int(math.Round(10*effectiveMult(1, 2))) != 13 {
		t.Fatal("tenth scaling drifted")
	}
	if healAmount(3, effectiveMult(2, 1), 20) != 26 {
		t.Fatalf("heal %d", healAmount(3, effectiveMult(2, 1), 20))
	}
	if int(math.Round(float64(3)*effectiveMult(0.5, 1))) != 2 {
		t.Fatal("poison dps")
	}
}

func TestTownQuestShopAndSkills(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		legacyQuests := 0
		for id := range w.content.Quests {
			if id < 200 {
				legacyQuests++
			}
		}
		if len(w.content.Shops) != 2 || legacyQuests != 12 {
			return fmt.Errorf("catalog shop=%d quest=%d", len(w.content.Shops), len(w.content.Quests))
		} // 12 = 3 legacy kill quests + 9 G13 guide quests (100-108)
		npcs := 0
		for _, e := range w.entities {
			if e.Kind == "npc" {
				npcs++
			}
		}
		// 1-7 stand in Lorencia; 8-10 are the teleporters of the other maps.
		if _, _, ok := w.findNPC(8); npcs != 7 || ok {
			return fmt.Errorf("lorencia npcs %d, noria teleporter here %v", npcs, ok)
		}
		shop, _, ok := w.findNPC(1)
		if !ok || shop.Kind != "npc" || shop.X != 56 || shop.Y != 48 || shop.HP != 1 {
			return fmt.Errorf("weapon npc %+v", shop)
		}
		hero := &Entity{ID: w.allocID(), Name: "hero", Kind: "player", X: shop.X, Y: shop.Y, SpawnIdx: -1}
		initPlayer(hero)
		w.entities[hero.ID] = hero
		w.grid.Add(hero.ID, hero.X, hero.Y)
		if ok, msg, _, _ := w.tryAttack(hero, shop.ID, 0, time.Unix(1_700_000_000, 0)); ok || msg != msgInvalidTarget || shop.HP != 1 {
			return fmt.Errorf("npc attack ok=%v msg=%s hp=%d", ok, msg, shop.HP)
		}

		hero.Gold = 200
		bought := w.buyResult(hero, 1, 101, 1)
		if bought.OK || bought.Msg != msgNotForSale || hero.Gold != 200 {
			return fmt.Errorf("weapon potion %+v gold=%d", bought, hero.Gold)
		}
		hero.X, hero.Y = 44, 62
		bought = w.buyResult(hero, 2, 101, 2)
		if !bought.OK || hero.Gold != 180 || bagCount(hero, 101) != 2 {
			return fmt.Errorf("buy %+v gold=%d potions=%d", bought, hero.Gold, bagCount(hero, 101))
		}
		var slot int
		for i, s := range hero.Inv {
			if s.TplID == 101 {
				slot = i
			}
		}
		partial := w.sellResult(hero, 2, slot, 1)
		if partial.OK || partial.Msg != msgBadCount || hero.Gold != 180 {
			return fmt.Errorf("partial sell %+v", partial)
		}
		sold := w.sellResult(hero, 2, slot, 2)
		if !sold.OK || hero.Gold != 190 || bagCount(hero, 101) != 0 {
			return fmt.Errorf("sell %+v gold=%d left=%d", sold, hero.Gold, bagCount(hero, 101))
		}

		hero.X, hero.Y = 32, 40
		far := w.talkResult(hero, 3)
		if far.OK || far.Msg != msgTooFar {
			return fmt.Errorf("far talk %+v", far)
		}
		hero.X, hero.Y = 50, 53
		dlg := w.talkResult(hero, 3)
		if !dlg.OK || dlg.NpcID != 3 || dlg.HasShop || len(dlg.Text) == 0 || fmt.Sprint(dlg.QuestIDs) != "[1 2 200]" {
			return fmt.Errorf("elder %+v", dlg)
		}
		if res := w.acceptQuest(hero, 3); res.OK || res.Msg != msgLevelLow {
			return fmt.Errorf("q3 %+v", res)
		}
		if res := w.acceptQuest(hero, 1); !res.OK || hero.Quests[1] == nil {
			return fmt.Errorf("accept %+v", res)
		}
		if res := w.acceptQuest(hero, 1); res.OK || res.Msg != msgAlreadyAccepted {
			return fmt.Errorf("second accept %+v", res)
		}
		again := w.talkResult(hero, 3)
		if fmt.Sprint(again.QuestIDs) != "[2 200]" {
			return fmt.Errorf("in progress listed %v", again.QuestIDs)
		}
		m := w.content.Monsters[1]
		m.Exp = 0
		w.content.Monsters[1] = m
		now := time.Unix(1_700_000_000, 0)
		for i := 0; i < 10; i++ {
			mob := &Entity{ID: w.allocID(), Kind: "monster", TplID: 1, X: 31, Y: 34, HP: 1, MaxHP: 1, SpawnIdx: -1}
			w.entities[mob.ID] = mob
			w.killMonster(mob, hero, now)
		}
		if hero.Quests[1].Kills[1] != 10 || hero.Exp != 0 || hero.Level != 1 {
			return fmt.Errorf("kills %+v exp=%d lv=%d", hero.Quests[1], hero.Exp, hero.Level)
		}
		ready := w.talkResult(hero, 3)
		if fmt.Sprint(ready.QuestIDs) != "[1 2 200]" {
			return fmt.Errorf("turn in %v", ready.QuestIDs)
		}
		for i := range hero.Inv {
			hero.Inv[i] = Item{TplID: 8, Count: 1}
		}
		full := w.completeQuest(hero, 1)
		if full.OK || full.Msg != msgBagFull || hero.Quests[1].Done || hero.Gold != 190 || hero.Exp != 0 {
			return fmt.Errorf("full %+v gold=%d exp=%d done=%v", full, hero.Gold, hero.Exp, hero.Quests[1].Done)
		}
		hero.Inv[0] = Item{}
		done := w.completeQuest(hero, 1)
		if !done.OK || !hero.Quests[1].Done || hero.Gold != 240 || hero.Level != 2 || hero.Exp != 0 || bagCount(hero, 2) != 1 {
			return fmt.Errorf("turn in %+v gold=%d lv=%d exp=%d sword=%d", done, hero.Gold, hero.Level, hero.Exp, bagCount(hero, 2))
		}

		hero.Class = classMage
		mp := hero.MP
		if ok, msg, _, _ := w.tryAttack(hero, shop.ID, 101, now); ok || msg != msgClassMismatch || hero.MP != mp {
			return fmt.Errorf("class ok=%v msg=%s mp=%d/%d", ok, msg, hero.MP, mp)
		}
		hero.MP = 100
		grantLearned(hero, 203, 1)
		if ok, msg, _, _ := w.tryAttack(hero, 0, 203, now); !ok || msg != msgOK || hero.ShieldPct != 35 || hero.MP != 75 {
			return fmt.Errorf("shield ok=%v msg=%s pct=%d mp=%d", ok, msg, hero.ShieldPct, hero.MP)
		}
		hero.HP, hero.MaxHP = 100, 100
		w.applyDamage(&Entity{Kind: "monster"}, hero, 0, 100, now, false)
		if hero.HP != 35 {
			return fmt.Errorf("shielded hp %d", hero.HP)
		}

		hero.Class = classTaoist
		applyClassBase(nil, hero)
		w.recompute(hero, false)
		hero.HP = 10
		hero.ShieldUntil = time.Time{}
		hero.ShieldPct = 0
		grantLearned(hero, 303, 1)
		grantLearned(hero, 302, 1)
		if ok, msg, _, _ := w.tryAttack(hero, hero.ID, 303, now.Add(time.Second)); !ok || msg != msgOK || hero.HP != 36 || hero.Matk != 3 || hero.MP != 31 {
			return fmt.Errorf("heal ok=%v msg=%s hp=%d matk=%d mp=%d", ok, msg, hero.HP, hero.Matk, hero.MP)
		}
		volley := &Entity{ID: w.allocID(), Kind: "monster", TplID: 1, X: hero.X + 1, Y: hero.Y, HP: 40, MaxHP: 40, SpawnIdx: -1}
		w.entities[volley.ID] = volley
		w.grid.Add(volley.ID, volley.X, volley.Y)
		if ok, msg, _, _ := w.tryAttack(hero, volley.ID, 302, now.Add(2*time.Second)); !ok || msg != msgOK || volley.HP >= 40 || volley.PoisonDPS != 0 {
			return fmt.Errorf("volley ok=%v msg=%s hp=%d dps=%d", ok, msg, volley.HP, volley.PoisonDPS)
		}
		if res := w.acceptQuest(hero, 2); !res.OK {
			return fmt.Errorf("q2 %+v", res)
		}
		poisoned := &Entity{ID: w.allocID(), Kind: "monster", TplID: 3, X: 31, Y: 34, HP: 2, MaxHP: 2, SpawnIdx: -1}
		w.entities[poisoned.ID] = poisoned
		w.grid.Add(poisoned.ID, poisoned.X, poisoned.Y)
		w.applyPoison(hero, poisoned, SkillTpl{ID: 202, DurationMs: 10000}, 0.5, now.Add(2*time.Second))
		if poisoned.PoisonDPS != 2 || poisoned.HP != 2 {
			return fmt.Errorf("poison dps=%d hp=%d", poisoned.PoisonDPS, poisoned.HP)
		}
		w.tickBuffs(0.9, now.Add(3*time.Second))
		if poisoned.HP != 2 {
			return fmt.Errorf("poison ticked early hp=%d", poisoned.HP)
		}
		w.tickBuffs(0.1, now.Add(3*time.Second))
		if poisoned.HP != 0 || w.entities[poisoned.ID] != nil || hero.Quests[2].Kills[3] != 1 {
			return fmt.Errorf("poison kill hp=%d present=%v kills=%v", poisoned.HP, w.entities[poisoned.ID] != nil, hero.Quests[2])
		}

		hero.SkillLevel = map[int]int{}
		hero.SkillExp = map[int]int{}
		pad := &Entity{ID: w.allocID(), Kind: "monster", TplID: 1, X: hero.X + 1, Y: hero.Y, HP: 100000, MaxHP: 100000, Def: 0, SpawnIdx: -1}
		w.entities[pad.ID] = pad
		w.grid.Add(pad.ID, pad.X, pad.Y)
		hero.Class = classWarrior
		hero.MP = 50
		t0 := now.Add(time.Minute)
		for i := 0; i < 30; i++ {
			if ok, msg, _, _ := w.tryAttack(hero, pad.ID, 0, t0.Add(time.Duration(i)*600*time.Millisecond)); !ok {
				return fmt.Errorf("swing %d %s", i, msg)
			}
		}
		if hero.SkillLevel[0] != 2 || hero.SkillExp[0] != 0 {
			return fmt.Errorf("skill lv=%d exp=%d", hero.SkillLevel[0], hero.SkillExp[0])
		}

		hero.AccountID = 7
		snap := w.snapshotPlayer(hero)
		db := store.NewMemory()
		if err := db.SavePlayer(t.Context(), snap); err != nil {
			return err
		}
		snap.SkillLevels[0] = 9
		snap.Quests[2].Kills[3] = 0
		got, err := db.LoadPlayer(t.Context(), 7)
		if err != nil || got.SkillLevels[0] != 2 || got.Quests[2].Kills[3] != 1 || got.Quests[1].Done != true {
			return fmt.Errorf("clone %+v err=%v", got, err)
		}
		return nil
	})
}
