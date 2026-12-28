package game

import (
	"fmt"
	"path/filepath"
	"reflect"
	"testing"

	"mirserver/internal/conf"
)

func TestElbelandRealmAndSpawns(t *testing.T) {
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
		if m.ID == ElbelandMapID {
			def = m
			foundDef = true
			break
		}
	}
	if !foundDef {
		t.Fatal("elbeland missing from server.yaml")
	}
	if def.Name != ElbelandName || def.MinLevel != ElbelandMinLevel || def.Fee != ElbelandFee {
		t.Fatalf("server.yaml entry %+v must match elbeland.go constants", def)
	}
	if !reflect.DeepEqual(def.Safe, [][4]int{ElbelandSafeZone}) {
		t.Fatalf("safe zone %+v want %v", def.Safe, ElbelandSafeZone)
	}

	d := r.defs[ElbelandMapID]
	if d.Instance || d.DirectEntryOnly || d.MinLevel != ElbelandMinLevel || d.Fee != ElbelandFee || !reflect.DeepEqual(d.Safe, [][4]int{ElbelandSafeZone}) {
		t.Fatalf("definition %+v", d)
	}
	found := false
	for _, target := range r.teleportTargets("devias") {
		if target.MapID == ElbelandMapID {
			found = target.Name == ElbelandName && target.MinLevel == ElbelandMinLevel && target.Fee == ElbelandFee
		}
	}
	if !found {
		t.Fatal("missing/incorrect elbeland teleport destination")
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

	// 定稿 2026-11-13：band 110–150；无 Boss。
	// HP = PC 表按比例放大（elbeland-report.md）；combat from dungeon_guard Lv45 × (Lv/45); atk = damageMax.
	levels := []int{110, 112, 120, 125, 129, 134, 140, 146, 150}
	hp := []int{1650, 1680, 2123, 3421, 3870, 4020, 4667, 8149, 9375}
	resp := []int{20, 20, 20, 25, 25, 25, 30, 30, 30}
	keys := []string{"spider", "strange_rabbit", "polluted_butterfly", "hideous_rabbit", "werewolf", "cursed_lich", "totem_golem", "grizzly", "grizzly_captain"}
	want := []SpawnTpl{}
	for i := 0; i < 9; i++ {
		id := ElbelandTplFirst + i
		m := c.Monsters[id]
		if m.ID != "elbeland_"+keys[i] || m.Level != levels[i] || m.HP != hp[i] || m.RespawnSec != resp[i] || m.Boss || m.Rank != "normal" {
			t.Fatalf("template %+v", m)
		}
		want = append(want, SpawnTpl{Map: ElbelandMapID, TplID: id, X: 18 + (i%3)*22, Y: 24 + (i/3)*16, Count: 2, Radius: 2})
	}
	got := []SpawnTpl{}
	for _, s := range c.Spawns {
		if s.Map == ElbelandMapID {
			got = append(got, s)
		}
	}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("spawns %+v want %+v", got, want)
	}
	w := r.World(ElbelandMapID)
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
		if x != ElbelandSpawnX || y != ElbelandSpawnY || !w.inSafeZone(x, y) || !w.terrain.IsWalkable(x, y) {
			return fmt.Errorf("invalid safe arrival %d,%d", x, y)
		}
		t.Logf("Elbeland: 9 groups / 18 live monsters; teleport Lv%d / %d, safe arrival (%d,%d)", ElbelandMinLevel, ElbelandFee, ElbelandSpawnX, ElbelandSpawnY)
		return nil
	})
}
