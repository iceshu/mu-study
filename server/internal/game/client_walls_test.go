package game

import (
	"encoding/json"
	"os"
	"path/filepath"
	"testing"

	"mirserver/internal/conf"
)

// Client prediction must block exactly the tiles the server rejects; any
// difference is an invisible wall (client-only) or a rubber-band (server-only).
func TestClientWallsMatchServerTerrain(t *testing.T) {
	root := moduleRoot(t)
	b, err := os.ReadFile(filepath.Join(root, "../client/godot/assets/map_data.json"))
	if err != nil {
		t.Fatal(err)
	}
	var client struct {
		Maps map[string]struct {
			Width, Height int
			Walls         [][4]int
		}
	}
	if err := json.Unmarshal(b, &client); err != nil {
		t.Fatal(err)
	}
	cfg, err := conf.Load(filepath.Join(root, "configs/server.yaml"))
	if err != nil {
		t.Fatal(err)
	}
	maps, err := LoadMaps(cfg.Maps, root)
	if err != nil {
		t.Fatal(err)
	}
	checked := 0
	for _, m := range maps {
		cm, ok := client.Maps[m.Def.ID]
		if !ok {
			continue // Region maps with their own client data (calmness, elbeland, darkforest, crywolf, kanturu).
		}
		checked++
		if cm.Width != m.Terrain.Width() || cm.Height != m.Terrain.Height() {
			t.Errorf("%s size client %dx%d server %dx%d", m.Def.ID, cm.Width, cm.Height, m.Terrain.Width(), m.Terrain.Height())
			continue
		}
		walls := map[Point]bool{}
		for _, r := range cm.Walls {
			for y := r[1]; y <= r[3]; y++ {
				for x := r[0]; x <= r[2]; x++ {
					walls[Point{X: x, Y: y}] = true
				}
			}
		}
		mismatch := 0
		for y := range cm.Height {
			for x := range cm.Width {
				if m.Terrain.IsWalkable(x, y) == walls[Point{X: x, Y: y}] {
					if mismatch == 0 {
						t.Errorf("%s first wall mismatch at %d,%d (client blocked=%v)", m.Def.ID, x, y, walls[Point{X: x, Y: y}])
					}
					mismatch++
				}
			}
		}
		if mismatch > 0 {
			t.Errorf("%s: %d tiles differ", m.Def.ID, mismatch)
		}
	}
	if checked == 0 {
		t.Fatal("no shared maps checked")
	}
}
