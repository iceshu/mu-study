package gamemap

import (
	"os"
	"path/filepath"
	"testing"
)

func TestNewbieMap(t *testing.T) {
	m := loadNewbie(t)
	if m.Width() != 64 || m.Height() != 64 || m.TileWidth() != 48 || m.TileHeight() != 48 {
		t.Fatalf("size %dx%d tile %dx%d", m.Width(), m.Height(), m.TileWidth(), m.TileHeight())
	}
	if m.IsWalkable(0, 0) || m.IsWalkable(63, 32) || m.IsWalkable(32, 63) || m.IsWalkable(-1, 0) || m.IsWalkable(32, 64) {
		t.Fatal("border or out-of-bounds tile was walkable")
	}
	if !m.IsWalkable(32, 32) || !m.IsWalkable(1, 1) || !m.IsWalkable(22, 32) || !m.IsWalkable(30, 32) {
		t.Fatal("expected open tiles to be walkable")
	}
	// Rectangles baked into configs/maps/newbie.tmj.
	if m.IsWalkable(12, 12) || m.IsWalkable(26, 30) || m.IsWalkable(28, 32) || m.IsWalkable(45, 44) {
		t.Fatal("obstacle tile was walkable")
	}
	sx, sy := m.Spawn()
	if sx != 32 || sy != 32 {
		t.Fatalf("spawn = %d,%d", sx, sy)
	}
}

func TestFindPathAroundWall(t *testing.T) {
	m := loadNewbie(t)
	path, ok := m.FindPath(22, 32, 30, 32)
	if !ok || len(path) < 2 {
		t.Fatal("expected a path around the wall")
	}
	if path[0].X != 22 || path[0].Y != 32 || path[len(path)-1].X != 30 || path[len(path)-1].Y != 32 {
		t.Fatalf("endpoints = %+v", path)
	}
	wentAround := false
	for i, p := range path {
		if !m.IsWalkable(p.X, p.Y) {
			t.Fatalf("path point not walkable: %+v", p)
		}
		if p.X >= 24 && p.X <= 28 && p.Y >= 24 && p.Y <= 40 {
			t.Fatalf("path cuts the wall at %+v", p)
		}
		if p.Y < 24 || p.Y > 40 {
			wentAround = true
		}
		if i == 0 {
			continue
		}
		dx := abs(p.X - path[i-1].X)
		dy := abs(p.Y - path[i-1].Y)
		if dx > 1 || dy > 1 || (dx == 0 && dy == 0) {
			t.Fatalf("points not 8-adjacent: %+v -> %+v", path[i-1], p)
		}
	}
	if !wentAround {
		t.Fatal("path did not go around the wall")
	}

	if _, ok := m.FindPath(22, 32, 26, 30); ok {
		t.Fatal("target inside the wall returned a path")
	}
	if _, ok := m.FindPath(0, 0, 32, 32); ok {
		t.Fatal("blocked start returned a path")
	}
	stay, ok := m.FindPath(32, 32, 32, 32)
	if !ok || len(stay) != 1 || stay[0].X != 32 || stay[0].Y != 32 {
		t.Fatalf("stay = %+v ok=%v", stay, ok)
	}
}

func TestParseRejectsBadMaps(t *testing.T) {
	if _, err := Parse([]byte(`{"width":2,"height":2,"tilewidth":48,"tileheight":48,"layers":[]}`)); err == nil {
		t.Fatal("missing collision layer")
	}
	badLen := `{"width":2,"height":2,"tilewidth":48,"tileheight":48,"layers":[{"name":"collision","type":"tilelayer","data":[0,0,0]}]}`
	if _, err := Parse([]byte(badLen)); err == nil {
		t.Fatal("short collision data")
	}
	blockedCenter := `{"width":2,"height":2,"tilewidth":48,"tileheight":48,"layers":[{"name":"collision","type":"tilelayer","width":2,"height":2,"data":[1,1,1,0]}]}`
	m, err := Parse([]byte(blockedCenter))
	if err != nil {
		t.Fatal(err)
	}
	sx, sy := m.Spawn()
	if !m.IsWalkable(sx, sy) {
		t.Fatalf("spawn %d,%d not walkable", sx, sy)
	}
}

func TestLorenciaTown(t *testing.T) {
	m, err := Load(filepath.Join(moduleRoot(t), "configs", "maps", "lorencia.tmj"))
	if err != nil {
		t.Fatal(err)
	}
	if m.Width() != 100 || m.Height() != 100 {
		t.Fatalf("size %dx%d", m.Width(), m.Height())
	}
	sx, sy := m.Spawn()
	if sx != 50 || sy != 55 || !m.IsWalkable(sx, sy) {
		t.Fatalf("spawn %d,%d", sx, sy)
	}
	if m.IsWalkable(-1, 50) || m.IsWalkable(100, 50) || m.IsWalkable(50, -1) || m.IsWalkable(50, 100) {
		t.Fatal("out-of-bounds border was open")
	}
	// Lorencia has 0 walls inside map bounds; every tile [0..99] is open and walkable,
	// including the full square around (50, 50) where old buildings/north wall used to sit.
	for y := 44; y <= 56; y++ {
		for x := 44; x <= 56; x++ {
			if !m.IsWalkable(x, y) {
				t.Fatalf("lorencia tile %d,%d blocked near (50,50)", x, y)
			}
		}
	}
	for _, p := range [][2]int{{0, 50}, {99, 50}, {50, 0}, {50, 99}, {40, 50}, {60, 50}, {50, 45}, {45, 65}, {50, 65}, {49, 65}, {51, 65}, {40, 55}, {60, 55}} {
		if !m.IsWalkable(p[0], p[1]) {
			t.Fatalf("lorencia tile %d,%d blocked", p[0], p[1])
		}
	}
	for y := 55; y <= 68; y++ {
		if !m.IsWalkable(50, y) {
			t.Fatalf("south road blocked at %d", y)
		}
	}
}

func loadNewbie(t *testing.T) *Map {
	t.Helper()
	m, err := Load(filepath.Join(moduleRoot(t), "configs", "maps", "newbie.tmj"))
	if err != nil {
		t.Fatal(err)
	}
	return m
}

func moduleRoot(t *testing.T) string {
	t.Helper()
	dir, err := os.Getwd()
	if err != nil {
		t.Fatal(err)
	}
	for {
		if _, err := os.Stat(filepath.Join(dir, "go.mod")); err == nil {
			return dir
		}
		parent := filepath.Dir(dir)
		if parent == dir {
			t.Fatal("go.mod not found")
		}
		dir = parent
	}
}
