package game

import (
	"math"
	"mirserver/internal/conf"
	"path/filepath"
	"slices"
	"testing"
	"time"
)

func regionalLevel(m MonsterTpl) int {
	if m.Level > 0 {
		return m.Level
	}
	return max(1, int(math.Floor(float64(m.DamageMax)/2.497+0.5)))
}

// Derive spawnability from bundled spawns, configured world bosses, and the
// same event wave/phase constants used by the runtime, not a quest allowlist.
func regionalSpawns(t *testing.T, c *Content) map[string]map[int]int {
	t.Helper()
	out := map[string]map[int]int{}
	add := func(m string, id, count int) {
		if out[m] == nil {
			out[m] = map[int]int{}
		}
		out[m][id] += count
	}
	for _, s := range c.Spawns {
		add(s.Map, s.TplID, s.Count)
	}
	boss, err := LoadBossContest(filepath.Join(moduleRoot(t), "configs/worldboss.yaml"))
	if err != nil {
		t.Fatal(err)
	}
	add(boss.Map, boss.MonsterTpl, 1)
	for _, id := range bcWaveTpls {
		add("bloodcastle", id, bcWaveAlive)
	}
	add("bloodcastle", bcBossTpl, 1)
	for _, id := range dsWaveTpls {
		add("devilsquare", id, dsAlive)
	}
	add("devilsquare", dsBossTpl, 1)
	return out
}

func TestRegionalQuestCatalog(t *testing.T) {
	c := loadTestContent(t)
	spawns := regionalSpawns(t, c)
	catalog, _, err := c.buildCatalog()
	if err != nil {
		t.Fatal(err)
	}
	cfg, err := conf.Load(filepath.Join(moduleRoot(t), "configs/server.yaml"))
	if err != nil {
		t.Fatal(err)
	}
	entry := map[string]int{}
	for _, m := range cfg.Maps {
		entry[m.ID] = m.MinLevel
	}
	ids := []int{}
	for id := range c.Quests {
		if id >= 200 {
			ids = append(ids, id)
		}
	}
	slices.Sort(ids)
	if len(ids) == 0 {
		t.Fatal("no regional quests")
	}
	previous := map[string]int{}
	normalCount := map[string]int{}
	bossCount := map[string]int{}
	bossIndex := 0
	for _, id := range ids {
		q := c.Quests[id]
		if q.AutoStart || q.AutoComplete || q.Target != nil || len(q.Objectives) != 1 {
			t.Fatalf("quest %d invalid shape: %+v", id, q)
		}
		o := q.Objectives[0]
		m, ok := c.Monsters[o.TplID]
		if !ok || o.Type != "kill" || m.Static {
			t.Fatalf("quest %d invalid target", id)
		}
		npc, ok := c.NPCs[q.NpcID]
		if !ok {
			t.Fatalf("quest %d missing giver", id)
		}
		targetMap := ""
		// Remote quests follow the catalog's first spawn; a local giver
		// anchors its chain even if the same monsters inhabit another map.
		for mid, mobs := range spawns {
			if q.NpcID == 3 {
				if point, ok := catalog.MonsterSpawns[o.TplID]; ok && point.Map != mid {
					continue
				}
			}
			if mobs[o.TplID] > 0 && (q.NpcID == 3 || npc.Map == mid) {
				if targetMap != "" {
					t.Fatalf("ambiguous target map for %d", id)
				}
				targetMap = mid
			}
		}
		if targetMap == "" {
			t.Fatalf("quest %d target not spawnable on giver map", id)
		}
		hasLocal := false
		for _, n := range c.NPCs {
			hasLocal = hasLocal || n.Map == targetMap
		}
		if hasLocal && npc.Map != targetMap {
			t.Fatalf("quest %d should use local NPC", id)
		}
		level := regionalLevel(m)
		// Accept level never undercuts the map's teleport entry level.
		if q.MinLevel != max(1, level-5, entry[targetMap]) {
			t.Fatalf("quest %d minLevel=%d target=%d entry=%d", id, q.MinLevel, level, entry[targetMap])
		}
		if q.Requires != previous[targetMap] {
			t.Fatalf("quest %d chain requires=%d want=%d", id, q.Requires, previous[targetMap])
		}
		if q.Requires != 0 {
			prev, exists := c.Quests[q.Requires]
			if !exists || q.Requires >= id || prev.NpcID != q.NpcID || regionalLevel(c.Monsters[prev.Objectives[0].TplID]) > level {
				t.Fatalf("quest %d broken chain", id)
			}
		}
		previous[targetMap] = id
		exp := int(math.Floor(0.5*float64(o.Count*m.Exp) + 0.5))
		gold := int(math.Floor(0.5*float64(o.Count)*float64(m.GoldMin+m.GoldMax)/2 + 0.5))
		item, count := 101, 5
		if m.Boss {
			bossCount[targetMap]++
			if o.Count != 1 {
				t.Fatalf("boss quest %d count=%d", id, o.Count)
			}
			exp, gold, item, count = 2*m.Exp, m.GoldMax, 201+bossIndex%5, 1
			bossIndex++
		} else {
			normalCount[targetMap]++
			want := max(10, min(20, 2*spawns[targetMap][o.TplID]))
			if m.Event {
				want = 20
			}
			if o.Count != want {
				t.Fatalf("quest %d density count=%d want=%d", id, o.Count, want)
			}
		}
		if q.Rewards.Exp != exp || q.Rewards.Gold != gold || len(q.Rewards.Items) != 1 || q.Rewards.Items[0] != (QuestItem{TplID: item, Count: count}) {
			t.Fatalf("quest %d rewards=%+v want exp=%d gold=%d item=%d x%d", id, q.Rewards, exp, gold, item, count)
		}
	}
	for mid, mobs := range spawns {
		hasNormal, hasBoss := false, false
		for tid := range mobs {
			m := c.Monsters[tid]
			hasNormal = hasNormal || !m.Boss && !m.Static
			hasBoss = hasBoss || m.Boss
		}
		if !hasNormal {
			continue
		}
		if normalCount[mid] < 2 || normalCount[mid] > 3 {
			t.Errorf("map %s normal quests=%d", mid, normalCount[mid])
		}
		wantBoss := 0
		if hasBoss {
			wantBoss = 1
		}
		if bossCount[mid] != wantBoss {
			t.Errorf("map %s boss quests=%d want=%d", mid, bossCount[mid], wantBoss)
		}
	}
}

func TestRegionalQuestHighMapLifecycle(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		var q QuestTpl
		for _, candidate := range w.content.Quests {
			if candidate.ID >= 200 && candidate.Requires == 0 && candidate.Objectives[0].TplID == 88 {
				q = candidate
			}
		}
		if q.ID == 0 {
			t.Fatal("missing first Kalima quest")
		}
		npc := w.content.NPCs[q.NpcID]
		hero := &Entity{ID: w.allocID(), Kind: "player", Class: classWarrior, Level: q.MinLevel, X: npc.X, Y: npc.Y, Gold: 100}
		applyClassBase(w.content, hero)
		w.recompute(hero, true)
		w.entities[hero.ID] = hero
		w.grid.Add(hero.ID, hero.X, hero.Y)
		dialog := w.talkResult(hero, q.NpcID)
		if !dialog.OK || !slices.Contains(dialog.QuestIDs, q.ID) {
			t.Fatalf("NPC 3 dialog missing high-map quest: %+v", dialog)
		}
		o := q.Objectives[0]
		w.advanceKillQuests(hero, o.TplID)
		if res := w.acceptQuest(hero, q.ID); !res.OK {
			t.Fatalf("accept: %+v", res)
		}
		if hero.Quests[q.ID].Kills[o.TplID] != 0 {
			t.Fatal("pre-accept kill counted")
		}
		if res := w.completeQuest(hero, q.ID); res.OK {
			t.Fatal("premature turn-in")
		}
		for range o.Count {
			mob := w.spawnMonster(o.TplID, 50, 68, -1, 0)
			if mob == nil {
				t.Fatal("spawn failed")
			}
			w.killMonster(mob, hero, time.Now())
		}
		if !questReady(q, hero.Quests[q.ID]) {
			t.Fatal("kills not tracked")
		}
		exp, gold, potions := hero.Exp, hero.Gold, bagCount(hero, 101)
		if res := w.completeQuest(hero, q.ID); !res.OK {
			t.Fatalf("turn-in: %+v", res)
		}
		if !hero.Quests[q.ID].Done || hero.Exp != exp+q.Rewards.Exp || hero.Gold != gold+q.Rewards.Gold || bagCount(hero, 101) != potions+5 {
			t.Fatalf("reward missing exp=%d gold=%d potions=%d", hero.Exp, hero.Gold, bagCount(hero, 101))
		}
		if res := w.completeQuest(hero, q.ID); res.OK {
			t.Fatal("duplicate reward")
		}
		return nil
	})
}
