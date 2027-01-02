package game

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/conf"
)

// Read the client authority without changing it; exercise the real server configs.
func TestDeviasRealmAndSpawns(t *testing.T) {
	root := moduleRoot(t)
	var region struct {
		Monsters []struct {
			Key, Name, Rank                                                    string
			Level, HP, Attack, Defense, Exp, RespawnTicks, X, Y, Count, Radius int
			Scale                                                              float64
		}
		NPCs []struct {
			ID, X, Y int
			Name     string
		}
	}
	readJSON := func(path string, dst any) {
		t.Helper()
		b, err := os.ReadFile(path)
		if err != nil {
			t.Fatal(err)
		}
		if err := json.Unmarshal(b, dst); err != nil {
			t.Fatal(err)
		}
	}
	readJSON(filepath.Join(root, "../client/godot/assets/icewind_region.json"), &region)
	var client struct {
		Maps map[string]struct {
			Width, Height, Tile, MinLevel, Fee int
			Spawn                              struct{ X, Y int }
			Walls                              [][4]int
			Portals                            []struct {
				X, Y   int
				Target string
			}
		}
	}
	readJSON(filepath.Join(root, "../client/godot/assets/map_data.json"), &client)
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
	w := r.World("devias")
	if w == nil {
		t.Fatal("devias world missing")
	}
	def := r.defs["devias"]
	cm := client.Maps["devias"]
	if def.Instance || def.MinLevel != cm.MinLevel || def.Fee != cm.Fee || len(def.Safe) != 1 || def.Safe[0] != [4]int{34, 4, 46, 16} {
		t.Fatalf("definition %+v", def)
	}
	var tmj struct{ Width, Height, TileWidth, TileHeight int }
	readJSON(filepath.Join(root, "configs/maps/devias.tmj"), &tmj)
	if tmj.Width != cm.Width || tmj.Height != cm.Height || tmj.TileWidth != cm.Tile || tmj.TileHeight != cm.Tile || len(cm.Walls) != 0 {
		t.Fatalf("map dimensions %+v", tmj)
	}
	callWorld(t, w, func(w *World) error {
		sx, sy := w.terrain.Spawn()
		if sx != cm.Spawn.X || sy != cm.Spawn.Y {
			return fmt.Errorf("spawn %d,%d", sx, sy)
		}
		walls := map[Point]bool{}
		for _, b := range cm.Walls {
			for y := b[1]; y <= b[3]; y++ {
				for x := b[0]; x <= b[2]; x++ {
					walls[Point{X: x, Y: y}] = true
				}
			}
		}
		for y := 0; y < cm.Height; y++ {
			for x := 0; x < cm.Width; x++ {
				if w.terrain.IsWalkable(x, y) == walls[Point{X: x, Y: y}] {
					return fmt.Errorf("wall mismatch %d,%d", x, y)
				}
			}
		}
		// Flood-fill guarantees an unblocked route, not merely clear destination tiles.
		seen := map[Point]bool{{X: sx, Y: sy}: true}
		queue := []Point{{X: sx, Y: sy}}
		for len(queue) > 0 {
			p := queue[0]
			queue = queue[1:]
			for _, d := range []Point{{X: 1}, {X: -1}, {Y: 1}, {Y: -1}} {
				n := Point{X: p.X + d.X, Y: p.Y + d.Y}
				if !seen[n] && w.terrain.IsWalkable(n.X, n.Y) {
					seen[n] = true
					queue = append(queue, n)
				}
			}
		}
		for _, p := range cm.Portals {
			if !seen[Point{X: p.X, Y: p.Y}] || r.World(p.Target) == nil {
				return fmt.Errorf("portal unreachable %+v", p)
			}
		}
		for _, n := range region.NPCs {
			found := false
			for _, e := range w.entities {
				if e.Kind == "npc" && e.TplID == n.ID && e.Name == n.Name && e.X == n.X && e.Y == n.Y {
					found = true
				}
			}
			if !found || !seen[Point{X: n.X, Y: n.Y}] {
				return fmt.Errorf("npc missing/unreachable %+v", n)
			}
		}
		ids := []int{14, 15, 16, 17, 39, 40, 18}
		if len(region.Monsters) != len(ids) {
			return fmt.Errorf("expected seven monsters")
		}
		total := 0
		for i, m := range region.Monsters {
			id := ids[i]
			tpl := content.Monsters[id]
			if tpl.ID != m.Key || tpl.Name != m.Name || tpl.Level != m.Level || tpl.HP != m.HP || tpl.Atk != m.Attack || tpl.Def != m.Defense || tpl.Exp != m.Exp || tpl.Scale != m.Scale || tpl.Rank != m.Rank || tpl.Boss != (m.Rank == "boss") || time.Duration(tpl.RespawnSec)*time.Second != time.Duration(m.RespawnTicks)*worldTick || tpl.DamageMin != 0 || tpl.DamageMax != 0 {
				return fmt.Errorf("template mismatch %+v vs %+v", tpl, m)
			}
			groups := 0
			for _, s := range content.Spawns {
				if s.Map == "devias" && s.TplID == id {
					groups++
					if s.X != m.X || s.Y != m.Y || s.Count != m.Count || s.Radius != m.Radius {
						return fmt.Errorf("spawn mismatch %+v", s)
					}
				}
			}
			if groups != 1 || w.countTpl(id) != m.Count {
				return fmt.Errorf("tpl %d: groups %d alive %d want %d", id, groups, w.countTpl(id), m.Count)
			}
			for _, e := range w.entities {
				if e.Kind != "monster" || e.TplID != id {
					continue
				}
				if !seen[Point{X: e.X, Y: e.Y}] || abs(e.X-m.X) > m.Radius || abs(e.Y-m.Y) > m.Radius {
					return fmt.Errorf("bad spawn %+v", e)
				}
				for _, s := range def.Safe {
					if e.X >= s[0] && e.X <= s[2] && e.Y >= s[1] && e.Y <= s[3] {
						return fmt.Errorf("monster in safe zone")
					}
				}
			}
			// Exercise death and the exact respawn deadline for every template.
			var victim *Entity
			for _, e := range w.entities {
				if e.Kind == "monster" && e.TplID == id && !e.Dead {
					victim = e
					break
				}
			}
			if victim == nil {
				return fmt.Errorf("tpl %d missing victim", id)
			}
			now := time.Unix(1_700_000_000, 0)
			w.killMonster(victim, nil, now)
			deadline := now.Add(time.Duration(tpl.RespawnSec) * time.Second)
			w.tickRespawn(deadline.Add(-time.Nanosecond))
			if w.countTpl(id) != m.Count-1 {
				return fmt.Errorf("tpl %d respawned early", id)
			}
			w.tickRespawn(deadline)
			if w.countTpl(id) != m.Count {
				return fmt.Errorf("tpl %d did not respawn", id)
			}
			total += m.Count
		}
		if alive := countSpawnMembers(w); alive != total {
			return fmt.Errorf("unexpected monsters %d want %d", alive, total)
		}
		t.Logf("Devias: %d perimeter walls, reachable portals/NPCs, 7 groups / %d monsters, stats and respawn matched", len(cm.Walls), total)
		return nil
	})
}
