package game

import (
	"fmt"
	"path/filepath"
	"testing"

	"mirserver/internal/conf"
)

// Keep this as a permanent real-config regression, not a synthetic map fixture.
func TestRaklionRealmAndSpawns(t *testing.T) {
	root := moduleRoot(t)
	cfg, err := conf.Load(filepath.Join(root, "configs/server.yaml"))
	if err != nil {
		t.Fatal(err)
	}
	maps, err := LoadMaps(cfg.Maps, root)
	if err != nil {
		t.Fatal(err)
	}
	content, err := LoadContent(filepath.Join(root, "configs"))
	if err != nil {
		t.Fatal(err)
	}
	r, err := NewRealm(RealmOptions{Maps: maps, DefaultMap: cfg.DefaultMap, Content: content, Log: discardLog()})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(r.Stop)
	w := r.World("raklion")
	if w == nil {
		t.Fatal("raklion shared world missing")
	}
	def := r.defs["raklion"]
	if def.Instance || def.MinLevel != 100 || def.Fee != 5000 {
		t.Fatalf("definition %+v", def)
	}
	targets := r.teleportTargets("devias")
	want := []string{"lorencia", "noria", "dungeon", "raklion", "atlans", "calmness", "elbeland", "darkforest", "loren", "crywolf", "kanturu", "kalima", "karutan", "tarkan", "kanturu_ruins", "icarus"}
	if len(targets) != len(want) {
		t.Fatalf("targets %+v", targets)
	}
	for i, id := range want {
		if targets[i].MapID != id {
			t.Fatalf("targets %+v", targets)
		}
	}
	callWorld(t, w, func(w *World) error {
		x, y := w.terrain.Spawn()
		if x != 40 || y != 12 {
			return fmt.Errorf("spawn %d,%d", x, y)
		}
		for y := 4; y <= 18; y++ {
			for x := 32; x <= 48; x++ {
				if !w.terrain.IsWalkable(x, y) {
					return fmt.Errorf("arrival/return area blocked at %d,%d", x, y)
				}
			}
		}
		groups := map[int]int{}
		expected := 0
		for _, sp := range content.Spawns {
			if sp.Map != "raklion" {
				continue
			}
			groups[sp.TplID]++
			expected += sp.Count
			if sp.TplID == 38 {
				if sp.X != 55 || sp.Y != 48 || sp.Count != 1 || sp.Radius != 2 {
					return fmt.Errorf("queen spawn %+v", sp)
				}
			} else if sp.Count < 2 || sp.Count > 3 || sp.Radius < 2 || sp.Radius > 3 {
				return fmt.Errorf("ordinary spawn %+v", sp)
			}
			for y := sp.Y - sp.Radius; y <= sp.Y+sp.Radius; y++ {
				for x := sp.X - sp.Radius; x <= sp.X+sp.Radius; x++ {
					if !w.terrain.IsWalkable(x, y) {
						return fmt.Errorf("tpl %d radius blocked at %d,%d", sp.TplID, x, y)
					}
					for _, safe := range def.Safe {
						if x >= safe[0] && x <= safe[2] && y >= safe[1] && y <= safe[3] {
							return fmt.Errorf("tpl %d inside safe zone", sp.TplID)
						}
					}
				}
			}
		}
		for id := 33; id <= 37; id++ {
			if groups[id] < 3 || groups[id] > 4 {
				return fmt.Errorf("tpl %d groups %d", id, groups[id])
			}
		}
		if groups[38] != 1 {
			return fmt.Errorf("queen groups %d", groups[38])
		}
		names := []string{"冰之魔犬", "冰之魔象", "冰之巨魔", "冰之魔蛛", "冰铁剑魂", "冰霜巨蛛"}
		hp := []int{68000, 77000, 84000, 88000, 95000, 150000}
		for i, name := range names {
			tpl := content.Monsters[33+i]
			if tpl.Name != name || tpl.HP != hp[i] || tpl.Boss != (i == 5) {
				return fmt.Errorf("template %+v", tpl)
			}
			for _, drop := range tpl.Drops {
				if _, ok := content.Items[drop.TplID]; !ok {
					return fmt.Errorf("unknown drop %d", drop.TplID)
				}
			}
		}
		actual := 0
		for _, e := range w.entities {
			if e.Kind == "monster" {
				actual++
			}
		}
		if actual != expected {
			return fmt.Errorf("monsters %d want %d", actual, expected)
		}
		t.Logf("Raklion loaded: 80x80, spawn (40,12), return area clear; %d groups / %d monsters; every radius tile walkable and outside safe zone", 16, actual)
		return nil
	})
}
