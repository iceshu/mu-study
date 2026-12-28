package game

import (
	"fmt"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestEquipStatsBagAndGold(t *testing.T) {
	w := newCombatWorld(t)
	content := loadTestContent(t)
	db := store.NewMemory()
	w.UseStore(db)
	callWorld(t, w, func(w *World) error {
		w.content = content
		hero := &Entity{ID: w.allocID(), Name: "hero", X: 32, Y: 32, AccountID: 7}
		initPlayer(hero)
		w.equipStarter(hero)
		w.entities[hero.ID] = hero
		w.grid.Add(hero.ID, hero.X, hero.Y)
		if hero.DmgMin != 4 || hero.Atk != 11 || hero.Def != 30 || hero.MaxHP != 185 || hero.HP != 185 || hero.MaxMP != 31 {
			return fmt.Errorf("starter dmg=%d-%d def=%d hp=%d/%d mp=%d", hero.DmgMin, hero.Atk, hero.Def, hero.HP, hero.MaxHP, hero.MaxMP)
		}
		if hero.Equip["weapon"].TplID != 1 || hero.Equip["armor"].TplID != 19 || hero.Equip["helmet"].TplID != 18 {
			return fmt.Errorf("starter gear %+v", hero.Equip)
		}

		hero.HP = 40
		hero.Inv[0] = Item{TplID: 3, Count: 1}
		hero.Class = 2
		ok, msg, slot := w.tryEquip(hero, 0)
		if ok || msg != msgClassMismatch || hero.Equip["weapon"].TplID != 1 {
			return fmt.Errorf("class gate ok=%v msg=%s weapon=%d", ok, msg, hero.Equip["weapon"].TplID)
		}
		hero.Class = 1
		ok, msg, _ = w.tryEquip(hero, 0)
		if ok || msg != msgStatLow {
			return fmt.Errorf("agi gate ok=%v msg=%s", ok, msg)
		}
		hero.Agi = 27
		before := hero.HP
		ok, msg, slot = w.tryEquip(hero, 0)
		if !ok || msg != msgOK || slot != "weapon" || hero.Equip["weapon"].TplID != 3 || hero.Inv[0].TplID != 1 {
			return fmt.Errorf("kris ok=%v msg=%s slot=%s bag=%+v weapon=%d", ok, msg, slot, hero.Inv[0], hero.Equip["weapon"].TplID)
		}
		if hero.HP != before || hero.MaxHP != 185 || hero.DmgMin != 9 || hero.Atk != 16 || hero.Def != 31 {
			return fmt.Errorf("kris stats hp=%d/%d dmg=%d-%d def=%d", hero.HP, hero.MaxHP, hero.DmgMin, hero.Atk, hero.Def)
		}

		// Equipment never stacks: equipping swaps the cells, and each piece
		// keeps its own enhancement level and excellent options.
		hero.Inv[5] = Item{TplID: 3, Count: 1, Level: 2, Exc: []string{"atkPct"}}
		ok, msg, _ = w.tryEquip(hero, 5)
		worn := hero.Equip["weapon"]
		if !ok || worn.Level != 2 || fmt.Sprint(worn.Exc) != "[atkPct]" || hero.Inv[5].TplID != 3 || hero.Inv[5].Level != 0 {
			return fmt.Errorf("instance swap ok=%v msg=%s worn=%+v bag=%+v", ok, msg, worn, hero.Inv[5])
		}
		// +2 adds 6 to both ends, then atkPct +2%: (9+6)*1.02=15, (16+6)*1.02=22.
		if hero.DmgMin != 15 || hero.Atk != 22 {
			return fmt.Errorf("enhanced dmg=%d-%d", hero.DmgMin, hero.Atk)
		}

		hero.Inv = [bagSize]Item{}
		hero.Inv[0] = Item{TplID: 101, Count: 98}
		for i := 1; i < bagSize; i++ {
			hero.Inv[i] = Item{TplID: 3, Count: 1}
		}
		dropID := w.allocID()
		w.drops = map[int64]*Drop{dropID: {ID: dropID, TplID: 101, Count: 2, X: 32, Y: 32, Expire: time.Now().Add(time.Minute)}}
		ok, msg, _, count, _, _ := w.tryPickUp(hero, dropID)
		if ok || msg != msgBagFull || count != 98 || w.drops[dropID] == nil {
			return fmt.Errorf("full bag ok=%v msg=%s count=%d drop=%v", ok, msg, count, w.drops[dropID] != nil)
		}
		hero.Inv[1] = Item{}
		ok, msg, tpl, count, _, _ := w.tryPickUp(hero, dropID)
		if !ok || tpl != 101 || count != 100 || hero.Inv[0].Count != 99 || hero.Inv[1].Count != 1 || w.drops[dropID] != nil {
			return fmt.Errorf("stack ok=%v msg=%s tpl=%d count=%d slot0=%d slot1=%d", ok, msg, tpl, count, hero.Inv[0].Count, hero.Inv[1].Count)
		}

		hero.HP = 40
		ok, msg, count = w.tryUseItem(hero, 101)
		if !ok || count != 99 || hero.HP != 90 || hero.Inv[0].Count != 98 {
			return fmt.Errorf("potion ok=%v msg=%s count=%d hp=%d slot=%d", ok, msg, count, hero.HP, hero.Inv[0].Count)
		}

		goldID := w.allocID()
		w.drops[goldID] = &Drop{ID: goldID, TplID: 0, Count: 12, X: 32, Y: 32, Expire: time.Now().Add(time.Minute)}
		ok, msg, tpl, count, _, _ = w.tryPickUp(hero, goldID)
		if !ok || tpl != 0 || count != 12 || hero.Gold != 12 || w.drops[goldID] != nil {
			return fmt.Errorf("gold ok=%v msg=%s tpl=%d count=%d gold=%d", ok, msg, tpl, count, hero.Gold)
		}

		if ok, msg = w.tryDiscard(hero, 1, hero.Inv[1].Count); !ok || !slotEmpty(hero.Inv[1]) {
			return fmt.Errorf("discard ok=%v msg=%s slot=%+v", ok, msg, hero.Inv[1])
		}

		hero.X, hero.Y = 34, 32
		w.savePlayer(hero)
		return nil
	})

	callWorld(t, w, func(w *World) error {
		loaded := &Entity{AccountID: 7, X: 1, Y: 1}
		ok, err := w.loadPlayerInto(loaded)
		if err != nil || !ok {
			return fmt.Errorf("load ok=%v err=%v", ok, err)
		}
		weapon := loaded.Equip["weapon"]
		if loaded.Gold != 12 || loaded.X != 34 || loaded.Y != 32 || weapon.TplID != 3 || weapon.Level != 2 || fmt.Sprint(weapon.Exc) != "[atkPct]" || loaded.Atk != 22 || loaded.Str != 28 || loaded.Agi != 27 {
			return fmt.Errorf("restored gold=%d pos=%d,%d weapon=%+v atk=%d str=%d agi=%d", loaded.Gold, loaded.X, loaded.Y, weapon, loaded.Atk, loaded.Str, loaded.Agi)
		}
		if loaded.Inv[0].TplID != 101 || loaded.Inv[0].Count != 98 {
			return fmt.Errorf("restored potion %+v", loaded.Inv[0])
		}
		loaded.Gold = 1
		fresh, err := db.LoadPlayer(t.Context(), 7)
		if err != nil || fresh.Gold != 12 {
			return fmt.Errorf("memory alias gold=%d err=%v", fresh.Gold, err)
		}

		loaded.Gold = 99
		loaded.lastSave = time.Now().Add(-6 * time.Minute)
		w.entities[loaded.ID] = loaded
		w.tickAutosave(time.Now())
		fresh, err = db.LoadPlayer(t.Context(), 7)
		if err != nil || fresh.Gold != 99 {
			return fmt.Errorf("autosave gold=%d err=%v", fresh.Gold, err)
		}
		loaded.Gold = 1
		loaded.lastSave = time.Now()
		w.tickAutosave(time.Now())
		fresh, err = db.LoadPlayer(t.Context(), 7)
		if err != nil || fresh.Gold != 99 {
			return fmt.Errorf("early autosave gold=%d err=%v", fresh.Gold, err)
		}

		dead := store.PlayerData{AccountID: 7, Name: "hero", Class: 1, Level: 1, HP: 0, MP: 5, MapID: "newbie", X: 34, Y: 32}
		w.applyPlayerData(loaded, dead)
		if loaded.Dead || loaded.HP != loaded.MaxHP || loaded.HP <= 0 {
			return fmt.Errorf("dead load hp=%d/%d dead=%v", loaded.HP, loaded.MaxHP, loaded.Dead)
		}
		w.applyPlayerData(loaded, store.PlayerData{AccountID: 7, Name: "hero", Class: 1, Level: 1, HP: 10, MP: 1, MapID: "other", X: 34, Y: 32})
		sx, sy := w.terrain.Spawn()
		if loaded.X != sx || loaded.Y != sy || loaded.HP != 10 {
			return fmt.Errorf("bad map pos=%d,%d hp=%d spawn=%d,%d", loaded.X, loaded.Y, loaded.HP, sx, sy)
		}
		return nil
	})
}

func TestRollDropsIncludesGold(t *testing.T) {
	w := newCombatWorld(t)
	content := loadTestContent(t)
	// Balance lives in monsters.yaml; pin a certain potion roll so the test checks the mechanism, not the chance.
	spider := content.Monsters[1]
	spider.Drops = []DropTpl{{TplID: 101, Count: 1, Chance: 1}}
	content.Monsters[1] = spider
	callWorld(t, w, func(w *World) error {
		w.content = content
		m := &Entity{ID: 50, Kind: "monster", TplID: 1, X: 32, Y: 32}
		w.rollDrops(m, nil, time.Now())
		var potion, gold *Drop
		for _, d := range w.drops {
			switch d.TplID {
			case 101:
				potion = d
			case 0:
				gold = d
			}
		}
		if potion == nil || potion.Count != 1 {
			return fmt.Errorf("potion missing")
		}
		if gold == nil || gold.Count < 5 || gold.Count > 15 {
			return fmt.Errorf("gold %+v", gold)
		}
		return nil
	})
}
