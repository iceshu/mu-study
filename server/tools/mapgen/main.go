// Command mapgen writes realm maps to configs/maps/*.tmj.
//
//	go -C server run ./tools/mapgen
//
// Layouts are code (maps.go) with fixed seeds, so the output is
// reproducible. Every map gets three layers: collision (what the server
// reads), ground (surface kind per tile), and props (buildings, trees,
// walls; each footprint is blocked). Before writing, each map is checked:
// spawn groups and NPCs from configs/*.yaml stand on walkable tiles that
// can be reached from the map spawn, every blocked tile shows something
// (a prop, water, rock, or lava), and Lorencia keeps the tiles the tests pin.
// After this, run `bun client/tools/gen-map.ts` for the client copy.
package main

import (
	"flag"
	"fmt"
	"os"
	"path/filepath"

	"gopkg.in/yaml.v3"
)

type spawnRow struct {
	Map    string `yaml:"map"`
	TplID  int    `yaml:"tplId"`
	X      int    `yaml:"x"`
	Y      int    `yaml:"y"`
	Radius int    `yaml:"radius"`
}

type npcRow struct {
	ID  int    `yaml:"id"`
	Map string `yaml:"map"`
	X   int    `yaml:"x"`
	Y   int    `yaml:"y"`
}

// spawnSet is the yaml content of one map.
type spawnSet struct {
	spawns []spawnRow
	npcs   []npcRow
}

func (s spawnSet) keepSpawns(g *grid) {
	for _, sp := range s.spawns {
		r := sp.Radius + 1
		g.keepRect(sp.X-r, sp.Y-r, sp.X+r, sp.Y+r)
	}
}

func (s spawnSet) keepNPCs(g *grid) {
	for _, n := range s.npcs {
		g.keepRect(n.X-1, n.Y-1, n.X+1, n.Y+1)
	}
}

func main() {
	configs := flag.String("configs", "configs", "server configs directory")
	only := flag.String("map", "", "generate only this map (default: all maps)")
	flag.Parse()
	var sf struct {
		Spawns []spawnRow `yaml:"spawns"`
	}
	var nf struct {
		NPCs []npcRow `yaml:"npcs"`
	}
	if err := readYAML(filepath.Join(*configs, "spawns.yaml"), &sf); err != nil {
		fail(err)
	}
	if err := readYAML(filepath.Join(*configs, "npcs.yaml"), &nf); err != nil {
		fail(err)
	}
	of := func(id string) spawnSet {
		var s spawnSet
		for _, sp := range sf.Spawns {
			if sp.Map == id {
				s.spawns = append(s.spawns, sp)
			}
		}
		for _, n := range nf.NPCs {
			if n.Map == id {
				s.npcs = append(s.npcs, n)
			}
		}
		return s
	}
	builders := []struct {
		id    string
		build func(spawnSet) *grid
	}{
		{"kanturu_ruins", kanturuRuins}, {"icarus", icarus}, {"tarkan", tarkan}, {"atlans", atlans}, {"lorencia", lorencia}, {"noria", noria}, {"devias", devias},
		{"dungeon", dungeon}, {"raklion", raklion}, {"calmness", calmness}, {"elbeland", elbeland}, {"darkforest", darkforest}, {"crywolf", crywolf}, {"kanturu", kanturu}, {"bloodcastle", bloodcastle}, {"devilsquare", devilsquare},
	}
	matched := false
	for _, b := range builders {
		if *only != "" && b.id != *only {
			continue
		}
		matched = true
		set := of(b.id)
		g := b.build(set)
		if err := validate(g, set); err != nil {
			fail(fmt.Errorf("%s: %w", b.id, err))
		}
		path := filepath.Join(*configs, "maps", b.id+".tmj")
		if err := g.write(path); err != nil {
			fail(err)
		}
		fmt.Printf("%-12s %3dx%-3d spawn %d,%d  props %d  spawns %d  npcs %d -> %s\n",
			g.ID, g.W, g.H, g.SpawnX, g.SpawnY, len(g.props), len(set.spawns), len(set.npcs), path)
	}
	if !matched {
		fail(fmt.Errorf("unknown map %q", *only))
	}
}

func validate(g *grid, set spawnSet) error {
	if !g.walkable(g.SpawnX, g.SpawnY) {
		return fmt.Errorf("spawn %d,%d blocked", g.SpawnX, g.SpawnY)
	}
	covered := make([]bool, len(g.coll))
	for _, p := range g.props {
		for y := p.Y; y < p.Y+p.H; y++ {
			for x := p.X; x < p.X+p.W; x++ {
				if !g.in(x, y) {
					return fmt.Errorf("prop %s at %d,%d leaves the map", p.Type, p.X, p.Y)
				}
				covered[g.at(x, y)] = true
			}
		}
	}
	for y := 0; y < g.H; y++ {
		for x := 0; x < g.W; x++ {
			i := g.at(x, y)
			if g.coll[i] && !covered[i] && !selfDrawn[g.ground[i]] {
				return fmt.Errorf("invisible wall at %d,%d", x, y)
			}
		}
	}
	reach := g.reachable()
	for _, sp := range set.spawns {
		if !g.walkable(sp.X, sp.Y) || !reach[g.at(sp.X, sp.Y)] {
			return fmt.Errorf("spawn group tpl %d at %d,%d is blocked or unreachable", sp.TplID, sp.X, sp.Y)
		}
	}
	for _, n := range set.npcs {
		if !g.walkable(n.X, n.Y) || !reach[g.at(n.X, n.Y)] {
			return fmt.Errorf("npc %d at %d,%d is blocked or unreachable", n.ID, n.X, n.Y)
		}
	}
	if g.ID == "lorencia" {
		return lorenciaPins(g)
	}
	return nil
}

// lorenciaPins are the tiles server tests and the headless client walk rely on.
func lorenciaPins(g *grid) error {
	if g.W != 100 || g.H != 100 || g.SpawnX != 50 || g.SpawnY != 55 {
		return fmt.Errorf("size or spawn moved")
	}
	for _, p := range [][2]int{{0, 50}, {99, 50}, {50, 0}, {50, 99}, {40, 50}, {60, 50}, {50, 45}, {45, 65}} {
		if g.walkable(p[0], p[1]) {
			return fmt.Errorf("%d,%d must be blocked", p[0], p[1])
		}
	}
	for _, p := range [][2]int{{50, 65}, {49, 65}, {51, 65}, {40, 55}, {60, 55}} {
		if !g.walkable(p[0], p[1]) {
			return fmt.Errorf("gate %d,%d blocked", p[0], p[1])
		}
	}
	for y := 55; y <= 68; y++ {
		if !g.walkable(50, y) {
			return fmt.Errorf("south road blocked at 50,%d", y)
		}
	}
	return nil
}

// reachable floods 4-way from the spawn. Diagonal steps need both sides
// open on the server, so 4-way reach is what a player can always walk.
func (g *grid) reachable() []bool {
	seen := make([]bool, len(g.coll))
	queue := [][2]int{{g.SpawnX, g.SpawnY}}
	seen[g.at(g.SpawnX, g.SpawnY)] = true
	for len(queue) > 0 {
		p := queue[0]
		queue = queue[1:]
		for _, d := range [][2]int{{1, 0}, {-1, 0}, {0, 1}, {0, -1}} {
			x, y := p[0]+d[0], p[1]+d[1]
			if g.walkable(x, y) && !seen[g.at(x, y)] {
				seen[g.at(x, y)] = true
				queue = append(queue, [2]int{x, y})
			}
		}
	}
	return seen
}

func readYAML(path string, dest any) error {
	b, err := os.ReadFile(path)
	if err != nil {
		return err
	}
	return yaml.Unmarshal(b, dest)
}

func fail(err error) {
	fmt.Fprintln(os.Stderr, "mapgen:", err)
	os.Exit(1)
}
