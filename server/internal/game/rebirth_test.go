package game

import (
	"context"
	"reflect"
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestRebirth(t *testing.T) {
	db := store.NewMemory()
	w := &World{players: db, content: loadTestContent(t)}
	now := time.Now()
	r := w.content.Rebirth
	e := &Entity{ID: 7, AccountID: 7, Name: "hero", Kind: "player", Level: r.Level, Class: 1, Exp: 456, Gold: r.Gold, SkillLevel: map[int]int{101: 2}}
	w.equipStarter(e)
	if len(e.Equip) == 0 {
		t.Fatal("fixture needs equipment")
	}
	e.Inv[0] = Item{TplID: tplBless, Count: 1}
	e.Inv[1] = Item{TplID: tplBless, Count: r.Gems - 1}
	e.Str += 100
	e.FreePoints = 75
	q := proto.RebirthRequest{Next: 1, Gold: r.Gold, Gems: r.Gems}
	reject := func(name string) {
		t.Helper()
		before := *e
		if msg := w.tryRebirth(e, q, now); msg == "" || !reflect.DeepEqual(before, *e) {
			t.Fatal(name, "not rejected atomically", msg)
		}
	}
	e.Level--
	reject("level")
	e.Level++
	e.Gold--
	reject("gold")
	e.Gold++
	e.Inv[1].Count--
	reject("gems")
	e.Inv[1].Count++
	w.dungeon = &dungeonRun{}
	reject("dungeon")
	w.dungeon = nil
	w.instance = true
	reject("instance")
	w.instance = false
	e.LastCombatAt = now
	reject("combat")
	e.LastCombatAt = time.Time{}
	w.trades = map[int64]*trade{7: {}}
	reject("trade")
	w.trades = nil
	q.Gold--
	reject("changed quote")
	q.Gold++
	w.players = failingBagStore{db}
	reject("disk failure")
	w.players = db
	if _, err := db.LoadPlayer(context.Background(), 7); err != store.ErrNotFound {
		t.Fatal(err)
	}
	gearCount := len(e.Equip)
	for n := 1; n <= maxRebirth; n++ {
		o := w.attrSyncOf(e).RebirthOffer
		if o.Gold != n*r.Gold || o.Gems != n*r.Gems || o.Title != r.Titles[n-1] {
			t.Fatal(n, o)
		}
		if n > 1 {
			e.Level = r.Level
			e.Gold = o.Gold
			e.Inv[0] = Item{TplID: tplBless, Count: o.Gems}
			reject("replay")
			q = proto.RebirthRequest{Next: n, Gold: o.Gold, Gems: o.Gems}
		}
		if msg := w.tryRebirth(e, q, now); msg != "" {
			t.Fatal(n, msg)
		}
		if o.Base == nil || *o.Base != (proto.RebirthBase{Str: e.Str, Agi: e.Agi, Vit: e.Vit, Ene: e.Ene}) || e.FreePoints != n*o.Points {
			t.Fatal("preview differs from actual reset", n, o.Base)
		}
		row, err := db.LoadPlayer(context.Background(), 7)
		if err != nil || row.Level != 1 || row.Exp != 0 || row.Rebirth != n || row.Gold != 0 || len(row.Inventory) != 0 || row.FreePoints != n*r.Points || row.Str != classOf(w.content, 1).Str || len(row.Equipment) != gearCount || row.SkillLevels[101] != 2 {
			t.Fatal(n, row, err)
		}
		row.Achievements.Title = firstRebirthTitle + n - 1
		if w.title(row.Achievements).Title != o.Title {
			t.Fatal("title", n)
		}
		base := *e
		base.Rebirth = 0
		w.recompute(&base, true)
		if e.MaxHP != base.MaxHP+base.MaxHP*n*r.Percent/100 || e.Atk != base.Atk+base.Atk*n*r.Percent/100 || e.HP != e.MaxHP || row.Power < w.combatPower(&base)+1000*n {
			t.Fatal("bonus", n)
		}
	}
	e.Level = r.Level
	e.Gold = 11 * r.Gold
	e.Inv[0] = Item{TplID: tplBless, Count: 11 * r.Gems}
	q = proto.RebirthRequest{Next: 11, Gold: e.Gold, Gems: e.Inv[0].Count}
	reject("cap")
	if w.rebirthOffer(e).Base != nil {
		t.Fatal("unexpected reset preview at cap")
	}
	row, _ := db.LoadPlayer(context.Background(), 7)
	loaded := &Entity{Class: 1, Kind: "player"}
	w.applyPlayerData(loaded, row)
	if loaded.Rebirth != 10 || loaded.SkillLevel[101] != 2 || len(loaded.Equip) != gearCount || loaded.MaxHP != e.MaxHP {
		t.Fatal("reload")
	}
	rows := buildLevelBoard([]rankCandidate{{Level: 400}, {Level: 1, Rebirth: 1}}, 2)
	if rows[0].Rebirth != 1 || rows[1].Rank != 2 {
		t.Fatal(rows)
	}
}
