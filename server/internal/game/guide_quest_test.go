package game

import (
	"fmt"
	"testing"
	"time"

	"mirserver/internal/conf"
	"mirserver/internal/proto"
)

// guideChainIDs is the G13 tutorial sequence in unlock order.
var guideChainIDs = []int{100, 101, 102, 103, 104, 105, 106, 107, 108}

var guideChainActions = []string{
	guideMove, guideAttack, guideSkill, guidePickup, guideEquip,
	guideAddStat, guideEnhance, guideTeleport, guideEvent,
}

// guideRealm builds a realm with the maps the G13 hooks test needs:
// lorencia (home), newbie (teleport target), devilsquare (event instance).
func guideRealm(t *testing.T) *Realm {
	t.Helper()
	maps, err := LoadMaps([]conf.MapDef{
		{ID: "lorencia", Path: "configs/maps/lorencia.tmj"},
		{ID: "newbie", Path: "configs/maps/newbie.tmj"},
		{ID: "devilsquare", Path: "configs/maps/devilsquare.tmj", Instance: true},
	}, moduleRoot(t))
	if err != nil {
		t.Fatal(err)
	}
	r, err := NewRealm(RealmOptions{Maps: maps, DefaultMap: "lorencia", Content: loadTestContent(t), Log: discardLog()})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(r.Stop)
	return r
}

func TestGuideQuestCatalog(t *testing.T) {
	c := loadTestContent(t)
	legacyCount := 0
	for id := range c.Quests {
		if id < 200 {
			legacyCount++
		}
	}
	if legacyCount != 12 {
		t.Fatalf("legacy quests=%d want 12 (3 kill + 9 guide)", legacyCount)
	}
	// Legacy kill quests untouched.
	for _, id := range []int{1, 2, 3} {
		q, ok := c.Quests[id]
		if !ok || q.AutoStart || q.AutoComplete || q.Requires != 0 {
			t.Fatalf("legacy quest %d mutated: %+v", id, q)
		}
		if len(q.Objectives) != 1 || q.Objectives[0].Type != "kill" {
			t.Fatalf("legacy quest %d objectives %+v", id, q.Objectives)
		}
	}
	prev := 0
	for i, id := range guideChainIDs {
		q, ok := c.Quests[id]
		if !ok {
			t.Fatalf("missing guide quest %d", id)
		}
		if i == 0 {
			if !q.AutoStart || q.Requires != 0 {
				t.Fatalf("quest %d should autoStart: %+v", id, q)
			}
		} else if q.Requires != prev || q.AutoStart {
			t.Fatalf("quest %d requires=%d autoStart=%v", id, q.Requires, q.AutoStart)
		}
		if !q.AutoComplete || len(q.Objectives) != 1 || q.Objectives[0].Type != guideChainActions[i] {
			t.Fatalf("quest %d objective %+v auto=%v", id, q.Objectives, q.AutoComplete)
		}
		prev = id
	}
}

func TestGuideQuestChainNoSkip(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	hero := &Entity{Kind: "player", Class: classWarrior, Level: 1, X: 50, Y: 50}
	applyClassBase(w.content, hero)
	w.recompute(hero, true)
	hero.Quests = map[int]*QuestState{}
	w.startGuideQuests(hero)
	if st := hero.Quests[100]; st == nil || st.Done {
		t.Fatalf("autoStart 100: %+v", hero.Quests)
	}
	for _, id := range guideChainIDs[1:] {
		if hero.Quests[id] != nil {
			t.Fatalf("quest %d unlocked too early", id)
		}
	}
	// Skipping ahead must not complete a locked quest.
	w.advanceGuide(hero, guideAttack)
	if hero.Quests[101] != nil || hero.Quests[100].Done {
		t.Fatalf("skip advanced chain: %+v", hero.Quests)
	}
	if res := w.acceptQuest(hero, 101); res.OK || res.Msg != msgQuestLocked {
		t.Fatalf("accept locked: %+v", res)
	}
	gold0 := hero.Gold
	w.advanceGuide(hero, guideMove)
	if !hero.Quests[100].Done || hero.Quests[101] == nil || hero.Quests[101].Done {
		t.Fatalf("after move: %+v", hero.Quests)
	}
	if hero.Gold <= gold0 || bagCount(hero, 101) < 3 {
		t.Fatalf("reward missing gold=%d bag=%d", hero.Gold, bagCount(hero, 101))
	}
	// Second move must not re-grant or skip.
	gold1 := hero.Gold
	w.advanceGuide(hero, guideMove)
	if hero.Gold != gold1 || hero.Quests[102] != nil {
		t.Fatalf("repeat move mutated state gold=%d quests=%v", hero.Gold, hero.Quests)
	}
}

func TestGuideQuestChainFull(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	hero := &Entity{Kind: "player", Class: classWarrior, Level: 1, X: 50, Y: 50, FreePoints: 0}
	applyClassBase(w.content, hero)
	w.recompute(hero, true)
	hero.Quests = map[int]*QuestState{}
	w.startGuideQuests(hero)

	assertStep := func(i int) error {
		id := guideChainIDs[i]
		st := hero.Quests[id]
		if st == nil || !st.Done {
			return fmt.Errorf("step %d quest %d not done: %+v", i, id, hero.Quests)
		}
		if i+1 < len(guideChainIDs) {
			nxt := guideChainIDs[i+1]
			if hero.Quests[nxt] == nil || hero.Quests[nxt].Done {
				return fmt.Errorf("step %d next %d bad: %+v", i, nxt, hero.Quests[nxt])
			}
			for _, later := range guideChainIDs[i+2:] {
				if hero.Quests[later] != nil {
					return fmt.Errorf("step %d leaked %d", i, later)
				}
			}
		}
		return nil
	}

	for i, action := range guideChainActions {
		switch action {
		case guideAddStat:
			hero.FreePoints = 1
			if res := w.addStatPoint(hero, "str"); !res.OK {
				t.Fatalf("add_stat: %+v", res)
			}
			w.advanceGuide(hero, guideAddStat)
		default:
			w.advanceGuide(hero, action)
		}
		if err := assertStep(i); err != nil {
			t.Fatal(err)
		}
	}
	for _, id := range guideChainIDs {
		if st := hero.Quests[id]; st == nil || !st.Done {
			t.Fatalf("chain incomplete at %d: %+v", id, st)
		}
	}
	if bagCount(hero, 101) < 3 {
		t.Fatalf("potion rewards missing: %d", bagCount(hero, 101))
	}
	// Jumping a finished chain must be a no-op.
	gold := hero.Gold
	w.advanceGuide(hero, guideMove)
	if hero.Gold != gold {
		t.Fatalf("post-chain move granted gold")
	}
}

func TestGuideQuestHooksViaHandlers(t *testing.T) {
	// Exercise the same actions the protocol handlers call after success,
	// including 1043 add_stat and 1052 event enter (P0 UI not required).
	// guideRealm loads the devilsquare instance map and the YAML content
	// (incl. the G13 guide quests). Install an event manager the same way
	// NewRealm does so 1052/eventEntry has somewhere to run.
	r := guideRealm(t)
	r.events = newEventManager(r, nil, time.Now())
	go r.events.loop()
	w := r.World("lorencia")
	if w == nil {
		t.Fatal("no lorencia")
	}
	var hero *Entity
	callWorld(t, w, func(w *World) error {
		hero = &Entity{ID: w.allocID(), Name: "guide", Kind: "player", Class: classWarrior, Level: 10, X: 50, Y: 53, Speed: tilePerSec, Gold: 2000, FreePoints: 5}
		applyClassBase(w.content, hero)
		hero.FreePoints = 5 // applyClassBase zeroes free points; the 1043 step needs some
		w.equipStarter(hero)
		w.recompute(hero, true)
		hero.Quests = map[int]*QuestState{}
		w.startGuideQuests(hero)
		w.entities[hero.ID] = hero
		w.grid.Add(hero.ID, hero.X, hero.Y)

		w.advanceGuide(hero, guideMove)
		if !hero.Quests[100].Done {
			return fmt.Errorf("move")
		}
		w.advanceGuide(hero, guideAttack)
		w.advanceGuide(hero, guideSkill)
		w.advanceGuide(hero, guidePickup)

		// Unequip starter weapon into bag, then re-equip → equip objective.
		if ok, msg := w.tryUnequip(hero, "weapon"); !ok {
			return fmt.Errorf("unequip: %s", msg)
		}
		slot := -1
		for i, it := range hero.Inv {
			tpl, known := w.itemTpl(it.TplID)
			if known && tpl.Type == "equip" {
				slot = i
				break
			}
		}
		if slot < 0 {
			return fmt.Errorf("no bag item after unequip")
		}
		ok, msg, _ := w.tryEquip(hero, slot)
		if !ok {
			return fmt.Errorf("equip: %s", msg)
		}
		w.advanceGuide(hero, guideEquip)

		if res := w.addStatPoint(hero, "str"); !res.OK {
			return fmt.Errorf("1043 add_stat: %+v", res)
		}
		w.advanceGuide(hero, guideAddStat)

		// Seed bless jewel + keep an equip in bag for enhance.
		if ok, msg := w.tryUnequip(hero, "weapon"); !ok {
			return fmt.Errorf("unequip2: %s", msg)
		}
		jewelSlot := -1
		itemSlot := -1
		for i, it := range hero.Inv {
			tpl, known := w.itemTpl(it.TplID)
			if known && tpl.Type == "equip" && itemSlot < 0 {
				itemSlot = i
			}
		}
		for i, it := range hero.Inv {
			if it.TplID == 0 {
				hero.Inv[i] = Item{TplID: tplBless, Count: 1}
				jewelSlot = i
				break
			}
		}
		if itemSlot < 0 || jewelSlot < 0 {
			return fmt.Errorf("enhance setup item=%d jewel=%d", itemSlot, jewelSlot)
		}
		res := w.tryEnhance(hero, itemSlot, jewelSlot)
		if !res.OK {
			return fmt.Errorf("enhance: %+v", res)
		}
		w.advanceGuide(hero, guideEnhance)

		// Teleport check (1049 path) — level/gold already set. The test realm
		// only has lorencia/newbie/arena, so target newbie (noria is not loaded).
		to, msg := w.teleportCheck(hero, "newbie")
		if to == nil || msg != "" {
			return fmt.Errorf("teleportCheck: %s", msg)
		}
		hero.Gold -= w.realm.defs["newbie"].Fee
		w.advanceGuide(hero, guideTeleport)

		// Open devil square entrance and enter (1052 path).
		run := &eventRun{
			def:   EventDef{ID: "devilsquare", Name: "恶魔广场", Kind: kindDevilSquare, Map: "devilsquare", MinLevel: 10, EntryX: 20, EntryY: 7},
			opens: time.Now().Add(-time.Second), starts: time.Now().Add(time.Minute), ends: time.Now().Add(time.Hour),
		}
		// Instance world stub so enterable succeeds; transfer is skipped by calling eventEntry only.
		inst, err := r.CreateInstance("devilsquare", func(iw *World) {
			_ = iw
		})
		if err != nil {
			return err
		}
		run.world = inst
		r.events.setRun("devilsquare", run)
		hero.X, hero.Y = 44, 55 // near 卡隆 (npc 7) at (43,56), within talkRange 3
		w.grid.Move(hero.ID, hero.X, hero.Y)
		got, emsg := w.eventEntry(hero, proto.EventEnterReq{EventID: "devilsquare", NpcID: 7})
		if got == nil || emsg != "" {
			return fmt.Errorf("eventEntry: %s", emsg)
		}
		w.advanceGuide(hero, guideEvent)
		if !hero.Quests[108].Done {
			return fmt.Errorf("guide event quest 108 not done")
		}
		return nil
	})
}
