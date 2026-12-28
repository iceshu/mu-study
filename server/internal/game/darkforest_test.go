package game

import (
	"fmt"
	"path/filepath"
	"reflect"
	"testing"

	"mirserver/internal/conf"
)

func TestDarkForestRealmAndSpawns(t *testing.T) {
	root := moduleRoot(t)
	cfg, err := conf.Load(filepath.Join(root, "configs/server.yaml"))
	if err != nil {
		t.Fatal(err)
	}
	maps, err := LoadMaps(cfg.Maps, root)
	if err != nil {
		t.Fatal(err)
	}
	c, err := LoadContent(filepath.Join(root, "configs"))
	if err != nil {
		t.Fatal(err)
	}
	r, err := NewRealm(RealmOptions{Maps: maps, DefaultMap: cfg.DefaultMap, Content: c, Log: discardLog()})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(r.Stop)

	var def conf.MapDef
	foundDef := false
	for _, m := range cfg.Maps {
		if m.ID == DarkForestMapID {
			def = m
			foundDef = true
			break
		}
	}
	if !foundDef {
		t.Fatal("darkforest missing from server.yaml")
	}
	if def.Name != DarkForestName || def.MinLevel != DarkForestMinLevel || def.Fee != DarkForestFee {
		t.Fatalf("server.yaml entry %+v must match darkforest.go constants", def)
	}
	if !reflect.DeepEqual(def.Safe, [][4]int{DarkForestSafeZone}) {
		t.Fatalf("safe zone %+v want %v", def.Safe, DarkForestSafeZone)
	}

	d := r.defs[DarkForestMapID]
	if d.Instance || d.DirectEntryOnly || d.MinLevel != DarkForestMinLevel || d.Fee != DarkForestFee || !reflect.DeepEqual(d.Safe, [][4]int{DarkForestSafeZone}) {
		t.Fatalf("definition %+v", d)
	}
	found := false
	for _, target := range r.teleportTargets("devias") {
		if target.MapID == DarkForestMapID {
			found = target.Name == DarkForestName && target.MinLevel == DarkForestMinLevel && target.Fee == DarkForestFee
		}
	}
	if !found {
		t.Fatal("missing/incorrect darkforest teleport destination")
	}
	const catalogSize = 109 // 1-59 map/event mobs + 60 world boss + 61-67 Dark Forest + 68-78 Crywolf + 79-87 Kanturu + 88-95 Kalima + 96-103 Karutan
	if len(c.Monsters) != catalogSize {
		t.Fatalf("catalog size %d want %d unique templates", len(c.Monsters), catalogSize)
	}
	for id := 1; id <= catalogSize; id++ {
		if c.Monsters[id].TplID != id {
			t.Fatalf("missing/colliding tpl %d", id)
		}
	}

	// 定稿 2026-11-13（锚定灰熊队长 + 卡利马公式）: band 110–150; Boss tpl 67 丛林召唤者（首领）。
	// HP = round(9375×Lv/150); combat from dungeon_guard Lv45 × (Lv/45); atk = damageMax.
	levels := []int{110, 118, 126, 134, 142, 150, 150}
	hp := []int{6875, 7375, 7875, 8375, 8875, 9375, 150000}
	resp := []int{20, 20, 25, 25, 30, 30, 600}
	keys := []string{"tree_elf", "brute", "assassin", "lifeform", "witch", "summoner", "summoner_boss"}
	names := []string{"丛林树精灵", "丛林残暴者", "丛林暗杀者", "丛林生命体", "丛林女巫师", "丛林召唤者", "丛林召唤者（首领）"}
	want := []SpawnTpl{}
	for i := 0; i < 7; i++ {
		id := DarkForestTplFirst + i
		m := c.Monsters[id]
		isBoss := id == DarkForestBossTpl
		rank := "normal"
		if isBoss {
			rank = "boss"
		}
		if m.ID != "darkforest_"+keys[i] || m.Name != names[i] || m.Level != levels[i] || m.HP != hp[i] || m.RespawnSec != resp[i] || m.Boss != isBoss || m.Rank != rank {
			t.Fatalf("template %+v", m)
		}
		s := SpawnTpl{Map: DarkForestMapID, TplID: id, X: 18 + (i%3)*22, Y: 24 + (i/3)*16, Count: 2, Radius: 2}
		if isBoss {
			s = SpawnTpl{Map: DarkForestMapID, TplID: id, X: 40, Y: 62, Count: 1, Radius: 0}
		}
		want = append(want, s)
	}
	got := []SpawnTpl{}
	for _, s := range c.Spawns {
		if s.Map == DarkForestMapID {
			got = append(got, s)
		}
	}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("spawns %+v want %+v", got, want)
	}
	w := r.World(DarkForestMapID)
	if w == nil {
		t.Fatal("missing shared world")
	}
	callWorld(t, w, func(w *World) error {
		if w.terrain.Width() != 80 || w.terrain.Height() != 80 {
			return fmt.Errorf("terrain must be 80x80")
		}
		for _, s := range got {
			for y := s.Y - s.Radius; y <= s.Y+s.Radius; y++ {
				for x := s.X - s.Radius; x <= s.X+s.Radius; x++ {
					if x < 0 || x >= 80 || y < 0 || y >= 80 || !w.terrain.IsWalkable(x, y) {
						return fmt.Errorf("spawn radius invalid %d,%d", x, y)
					}
				}
			}
		}
		counts := map[int]int{}
		for _, e := range w.entities {
			if e.Kind == "monster" {
				counts[e.TplID]++
			}
		}
		for _, s := range want {
			if counts[s.TplID] != s.Count {
				return fmt.Errorf("tpl %d entities %d want %d", s.TplID, counts[s.TplID], s.Count)
			}
		}
		x, y := w.terrain.Spawn()
		if x != DarkForestSpawnX || y != DarkForestSpawnY || !w.inSafeZone(x, y) || !w.terrain.IsWalkable(x, y) {
			return fmt.Errorf("invalid safe arrival %d,%d", x, y)
		}
		t.Logf("DarkForest: 6 groups x2 + boss = 13 live monsters; teleport Lv%d / %d, safe arrival (%d,%d)", DarkForestMinLevel, DarkForestFee, DarkForestSpawnX, DarkForestSpawnY)
		return nil
	})
}
