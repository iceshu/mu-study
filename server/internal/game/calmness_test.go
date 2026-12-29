package game

import (
	"fmt"
	"path/filepath"
	"reflect"
	"testing"

	"mirserver/internal/conf"
)

// Real config + live world regression, following Raklion's loading path.
func TestCalmnessRealmAndSpawns(t *testing.T) {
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
	d := r.defs["calmness"]
	if d.Instance || d.DirectEntryOnly || d.MinLevel != 150 || d.Fee != 10000 || !reflect.DeepEqual(d.Safe, [][4]int{{34, 6, 46, 18}}) {
		t.Fatalf("definition %+v", d)
	}
	found := false
	for _, target := range r.teleportTargets("devias") {
		if target.MapID == "calmness" {
			found = target.Name == "安宁池" && target.MinLevel == 150 && target.Fee == 10000
		}
	}
	if !found {
		t.Fatal("missing/incorrect calmness teleport destination")
	}
	if len(c.Monsters) != catalogSize {
		t.Fatalf("catalog size %d want %d unique templates", len(c.Monsters), catalogSize)
	}
	for id := 1; id <= catalogSize; id++ {
		if c.Monsters[id].TplID != id {
			t.Fatalf("missing/colliding tpl %d", id)
		}
	}
	levels := []int{95, 96, 102, 98, 100, 104, 97, 106, 107, 175}
	hp := []int{63275, 63950, 68000, 65300, 66650, 69350, 64625, 70700, 71375, 1400000}
	resp := []int{20, 20, 25, 20, 25, 25, 25, 30, 30, 600}
	keys := []string{"tree_spirit", "poison_tree_spirit", "cruel_tree_spirit", "shadow_minion", "shadow_knight", "shadow_warrior", "lightning_giant", "ghost_giant", "frost_giant", "medusa"}
	want := []SpawnTpl{}
	for i := 0; i < 10; i++ {
		id := 41 + i
		m := c.Monsters[id]
		rank := "normal"
		if i == 9 {
			rank = "boss"
		}
		if m.ID != "calmness_"+keys[i] || m.Level != levels[i] || m.HP != hp[i] || m.RespawnSec != resp[i] || m.Boss != (i == 9) || m.Rank != rank {
			t.Fatalf("template %+v", m)
		}
		s := SpawnTpl{Map: "calmness", TplID: id, X: 18 + (i%3)*22, Y: 24 + (i/3)*16, Count: 3, Radius: 2}
		if i >= 6 {
			s.Count = 2
		}
		if i == 9 {
			s.X = 40
			s.Y = 70
			s.Count = 1
			s.Radius = 0
		}
		want = append(want, s)
	}
	got := []SpawnTpl{}
	for _, s := range c.Spawns {
		if s.Map == "calmness" {
			got = append(got, s)
		}
	}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("spawns %+v want %+v", got, want)
	}
	w := r.World("calmness")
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
		if x != 40 || y != 12 || !w.inSafeZone(x, y) || !w.terrain.IsWalkable(x, y) {
			return fmt.Errorf("invalid safe arrival %d,%d", x, y)
		}
		t.Log("Calmness: 10 groups / 25 live monsters; teleport Lv150 / 10000, safe arrival (40,12)")
		return nil
	})
}
