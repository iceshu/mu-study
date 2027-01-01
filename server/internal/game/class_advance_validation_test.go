package game

import (
	"path/filepath"
	"testing"
	"time"
)

func TestClassAdvanceCatalogValidation(t *testing.T) {
	for _, tc := range []struct {
		name string
		edit func(*Content)
	}{
		{"unknown parent", func(c *Content) { cl := c.Classes[4]; cl.AdvanceFrom = 99; c.Classes[4] = cl }},
		{"invalid level", func(c *Content) { cl := c.Classes[4]; cl.AdvanceLevel = 0; c.Classes[4] = cl }},
		{"unknown quest", func(c *Content) { cl := c.Classes[4]; cl.AdvanceQuestID = 99; c.Classes[4] = cl }},
		{"cycle", func(c *Content) {
			cl := c.Classes[1]
			cl.AdvanceFrom = 4
			cl.AdvanceLevel = 150
			cl.AdvanceQuestID = 3
			c.Classes[1] = cl
		}},
		{"orphan requirements", func(c *Content) { cl := c.Classes[1]; cl.AdvanceLevel = 150; c.Classes[1] = cl }},
		{"ambiguous target", func(c *Content) { cl := c.Classes[5]; cl.AdvanceFrom = 1; c.Classes[5] = cl }},
	} {
		t.Run(tc.name, func(t *testing.T) {
			c, err := LoadContent(filepath.Join(moduleRoot(t), "configs"))
			if err != nil {
				t.Fatal(err)
			}
			tc.edit(c)
			if err := validateCatalog(c); err == nil {
				t.Fatal("invalid advancement accepted")
			}
		})
	}
}

func TestAdvancedClassesStatsSkillsAndPersistence(t *testing.T) {
	c, err := LoadContent(filepath.Join(moduleRoot(t), "configs"))
	if err != nil {
		t.Fatal(err)
	}
	for parent, next := range map[int]int{1: 4, 2: 5, 3: 6, 7: 8} {
		t.Run(c.Classes[next].Key, func(t *testing.T) {
			w := &World{content: c, entities: map[int64]*Entity{99: {ID: 99, Kind: "npc", TplID: 3, X: 10, Y: 10}}}
			e := &Entity{Kind: "player", Class: parent, Level: 150, X: 10, Y: 10, Str: 80, Agi: 60, Vit: 100, Ene: 100, Quests: map[int]*QuestState{3: {Done: true}}}
			w.recompute(e, true)
			oldHP := e.MaxHP
			w.talkResult(e, 3)
			cl := c.Classes[next]
			if e.Class != next || e.MaxHP <= oldHP || e.MaxMP != cl.BaseMP+100*int(cl.MPPerEne*10)/10 {
				t.Fatalf("new class curves not applied: %+v", e)
			}
			for _, sk := range cl.Skills {
				if !c.allowsClass(c.Skills[sk].Classes, e.Class) {
					t.Fatalf("cannot cast %d", sk)
				}
			}
			// Exercise the real cast authorization, not only the shared predicate.
			skill := cl.Skills[0]
			if _, msg, _, _ := w.tryAttack(e, 0, skill, time.Now()); msg == msgClassMismatch {
				t.Fatal("inherited skill rejected")
			}
			w.equipStarter(e)
			if len(e.Equip) == 0 {
				t.Fatal("inherited starter gear missing")
			}
			data := w.snapshotPlayer(e)
			loaded := &Entity{Kind: "player"}
			w.applyPlayerData(loaded, data)
			if loaded.Class != next || loaded.MaxHP != e.MaxHP {
				t.Fatalf("advancement lost on reload: class=%d hp=%d want=%d", loaded.Class, loaded.MaxHP, e.MaxHP)
			}
		})
	}
}
