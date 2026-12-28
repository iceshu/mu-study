package main

import (
	"encoding/json"
	"fmt"
	"math"
	"os"
	"sort"
)

// tilePx is the Tiled tile size. Prop objects are stored in pixels like Tiled.
const tilePx = 48

// Ground kinds (ground layer values). Kept in sync with client core/mapData.ts
// (generated) and art/ground/*.png. Blocking is decided by the collision
// layer alone; water, rock, and lava are the kinds that need no prop on top.
const (
	gDefault = 0
	gGrass   = 1
	gRoad    = 2
	gFloor   = 3
	gWater   = 4
	gBridge  = 5
	gDirt    = 6
	gSnow    = 7
	gIce     = 8
	gDungeon = 9
	gSand    = 10
	gForest  = 11
	gMoss    = 12
	gBCFloor = 13
	gDSFloor = 14
	gRock    = 15
	gLava    = 16
)

// selfDrawn ground kinds look blocked on their own; any other blocked tile
// must sit under a prop, or the player sees an invisible wall.
var selfDrawn = map[int]bool{gWater: true, gRock: true, gLava: true}

// propFoot is each prop's footprint in tiles. wall_h/wall_v are runs whose
// length is given at placement.
var propFoot = map[string][2]int{
	"tower":         {2, 2},
	"house_smith":   {5, 3},
	"house_bar":     {6, 3},
	"house_storage": {5, 2},
	"house_small":   {4, 3},
	"house_noria":   {4, 3},
	"snowhouse":     {5, 3},
	"fountain":      {3, 3},
	"well":          {2, 2},
	"tree":          {2, 2},
	"tree_s":        {1, 1},
	"bigtree":       {3, 3},
	"pine":          {1, 1},
	"snowpine":      {1, 1},
	"snowpine_big":  {2, 2},
	"bush":          {1, 1},
	"rock":          {1, 1},
	"rockbig":       {2, 2},
	"icerock":       {2, 2},
	"barrel":        {1, 1},
	"crate":         {1, 1},
	"mushroom":      {1, 1},
	"log":           {2, 1},
	"pillar":        {1, 1},
	"torch":         {1, 1},
	"altar":         {3, 3},
}

type prop struct {
	Type       string
	X, Y, W, H int
}

type grid struct {
	ID, Name, Theme string
	W, H            int
	SpawnX, SpawnY  int
	coll            []bool
	ground          []int
	keep            []bool // must stay walkable: roads, spawn circles, NPC tiles
	props           []prop
}

func newGrid(id, name, theme string, w, h, base int) *grid {
	g := &grid{ID: id, Name: name, Theme: theme, W: w, H: h,
		coll: make([]bool, w*h), ground: make([]int, w*h), keep: make([]bool, w*h)}
	for i := range g.ground {
		g.ground[i] = base
	}
	return g
}

func (g *grid) in(x, y int) bool { return x >= 0 && y >= 0 && x < g.W && y < g.H }
func (g *grid) at(x, y int) int  { return y*g.W + x }

func (g *grid) walkable(x, y int) bool { return g.in(x, y) && !g.coll[g.at(x, y)] }

// paint sets the ground kind over an inclusive rectangle.
func (g *grid) paint(x0, y0, x1, y1, kind int) {
	for y := max(y0, 0); y <= min(y1, g.H-1); y++ {
		for x := max(x0, 0); x <= min(x1, g.W-1); x++ {
			g.ground[g.at(x, y)] = kind
		}
	}
}

// solid paints a self-drawn blocking kind (water, rock, lava) over a rectangle.
func (g *grid) solid(x0, y0, x1, y1, kind int) {
	for y := max(y0, 0); y <= min(y1, g.H-1); y++ {
		for x := max(x0, 0); x <= min(x1, g.W-1); x++ {
			g.ground[g.at(x, y)] = kind
			g.coll[g.at(x, y)] = true
		}
	}
}

// open makes a rectangle walkable floor of kind (carving rooms out of rock).
func (g *grid) open(x0, y0, x1, y1, kind int) {
	for y := max(y0, 0); y <= min(y1, g.H-1); y++ {
		for x := max(x0, 0); x <= min(x1, g.W-1); x++ {
			g.ground[g.at(x, y)] = kind
			g.coll[g.at(x, y)] = false
		}
	}
}

// keepRect marks tiles that random scatter must leave open.
func (g *grid) keepRect(x0, y0, x1, y1 int) {
	for y := max(y0, 0); y <= min(y1, g.H-1); y++ {
		for x := max(x0, 0); x <= min(x1, g.W-1); x++ {
			g.keep[g.at(x, y)] = true
		}
	}
}

// fits reports whether a w×h footprint at (x, y) is inside, open, and not kept.
func (g *grid) fits(x, y, w, h int) bool {
	for ty := y; ty < y+h; ty++ {
		for tx := x; tx < x+w; tx++ {
			if !g.in(tx, ty) || g.coll[g.at(tx, ty)] || g.keep[g.at(tx, ty)] {
				return false
			}
		}
	}
	return true
}

func (g *grid) addProp(t string, x, y, w, h int) {
	for ty := y; ty < y+h; ty++ {
		for tx := x; tx < x+w; tx++ {
			g.coll[g.at(tx, ty)] = true
		}
	}
	g.props = append(g.props, prop{Type: t, X: x, Y: y, W: w, H: h})
}

// place puts a fixed-footprint prop with its bottom-left tile at (x, y).
// Hand-placed layout must fit; a mistake panics so the layout gets fixed.
func (g *grid) place(t string, x, y int) {
	f, ok := propFoot[t]
	if !ok {
		panic(fmt.Sprintf("%s: unknown prop %s", g.ID, t))
	}
	if !g.fits(x, y, f[0], f[1]) {
		panic(fmt.Sprintf("%s: %s at %d,%d does not fit", g.ID, t, x, y))
	}
	g.addProp(t, x, y, f[0], f[1])
}

// try places a prop if it fits and reports whether it did.
func (g *grid) try(t string, x, y int) bool {
	f := propFoot[t]
	if !g.fits(x, y, f[0], f[1]) {
		return false
	}
	g.addProp(t, x, y, f[0], f[1])
	return true
}

// wallH and wallV are castle wall runs. Wall tiles are hand-placed, so they
// ignore keep (a gate is simply a gap between runs).
func (g *grid) wallH(x0, x1, y int) { g.addProp("wall_h", x0, y, x1-x0+1, 1) }
func (g *grid) wallV(x, y0, y1 int) { g.addProp("wall_v", x, y0, 1, y1-y0+1) }

// rng is xorshift64* with a fixed seed: the same source writes the same map.
type rng struct{ s uint64 }

func (r *rng) next() uint64 {
	r.s ^= r.s >> 12
	r.s ^= r.s << 25
	r.s ^= r.s >> 27
	return r.s * 2685821657736338717
}

func (r *rng) intn(n int) int { return int(r.next() % uint64(n)) }

func (r *rng) pick(ts []string) string { return ts[r.intn(len(ts))] }

// cluster scatters n props of the given types within radius of (cx, cy).
func (g *grid) cluster(r *rng, cx, cy, radius, n int, types []string) {
	for range n * 6 {
		if n == 0 {
			return
		}
		x := cx + r.intn(2*radius+1) - radius
		y := cy + r.intn(2*radius+1) - radius
		if g.try(r.pick(types), x, y) {
			n--
		}
	}
}

// scatter drops n props anywhere inside the rectangle.
func (g *grid) scatter(r *rng, x0, y0, x1, y1, n int, types []string) {
	for range n * 8 {
		if n == 0 {
			return
		}
		if g.try(r.pick(types), x0+r.intn(x1-x0+1), y0+r.intn(y1-y0+1)) {
			n--
		}
	}
}

// edgeForest fills a band of width `band` along the map border with trees,
// then plugs every remaining band tile with a small prop. The whole band
// blocks, and every blocked tile shows something.
func (g *grid) edgeForest(r *rng, band int, big []string, small string) {
	inBand := func(x, y int) bool { return x < band || y < band || x >= g.W-band || y >= g.H-band }
	for y := 0; y < g.H; y++ {
		for x := 0; x < g.W; x++ {
			if inBand(x, y) && !g.coll[g.at(x, y)] && r.intn(3) > 0 {
				t := r.pick(big)
				f := propFoot[t]
				if x+f[0] <= g.W && y+f[1] <= g.H && g.bandFits(x, y, f[0], f[1], inBand) {
					g.addProp(t, x, y, f[0], f[1])
				}
			}
		}
	}
	for y := 0; y < g.H; y++ {
		for x := 0; x < g.W; x++ {
			if inBand(x, y) && !g.coll[g.at(x, y)] {
				g.addProp(small, x, y, 1, 1)
			}
		}
	}
}

func (g *grid) bandFits(x, y, w, h int, inBand func(int, int) bool) bool {
	for ty := y; ty < y+h; ty++ {
		for tx := x; tx < x+w; tx++ {
			if !g.in(tx, ty) || !inBand(tx, ty) || g.coll[g.at(tx, ty)] {
				return false
			}
		}
	}
	return true
}

// ellipse calls fn for every tile inside the ellipse.
func ellipse(cx, cy, rx, ry int, fn func(x, y int)) {
	for y := cy - ry; y <= cy+ry; y++ {
		for x := cx - rx; x <= cx+rx; x++ {
			dx := float64(x-cx) / (float64(rx) + 0.5)
			dy := float64(y-cy) / (float64(ry) + 0.5)
			if dx*dx+dy*dy <= 1 {
				fn(x, y)
			}
		}
	}
}

func round(f float64) int { return int(math.Round(f)) }

// ---- tmj ----

type tmjProp struct {
	Name  string `json:"name"`
	Type  string `json:"type"`
	Value any    `json:"value"`
}

type tmjObject struct {
	ID     int    `json:"id"`
	Type   string `json:"type"`
	X      int    `json:"x"`
	Y      int    `json:"y"`
	Width  int    `json:"width"`
	Height int    `json:"height"`
}

type tmjLayer struct {
	ID      int         `json:"id"`
	Name    string      `json:"name"`
	Type    string      `json:"type"`
	Width   int         `json:"width,omitempty"`
	Height  int         `json:"height,omitempty"`
	Data    []int       `json:"data,omitempty"`
	Objects []tmjObject `json:"objects,omitempty"`
	Opacity int         `json:"opacity"`
	Visible bool        `json:"visible"`
	X       int         `json:"x"`
	Y       int         `json:"y"`
}

type tmjFile struct {
	Type         string     `json:"type"`
	Orientation  string     `json:"orientation"`
	RenderOrder  string     `json:"renderorder"`
	Width        int        `json:"width"`
	Height       int        `json:"height"`
	TileWidth    int        `json:"tilewidth"`
	TileHeight   int        `json:"tileheight"`
	Infinite     bool       `json:"infinite"`
	NextLayerID  int        `json:"nextlayerid"`
	NextObjectID int        `json:"nextobjectid"`
	Properties   []tmjProp  `json:"properties"`
	Layers       []tmjLayer `json:"layers"`
	Tilesets     []struct{} `json:"tilesets"`
	Version      string     `json:"version"`
}

// write serializes the grid. Layer values are kind ids, not Tiled gids; the
// files are generated, never edited in Tiled.
func (g *grid) write(path string) error {
	coll := make([]int, len(g.coll))
	for i, b := range g.coll {
		if b {
			coll[i] = 1
		}
	}
	props := append([]prop(nil), g.props...)
	sort.SliceStable(props, func(i, j int) bool {
		if props[i].Y != props[j].Y {
			return props[i].Y < props[j].Y
		}
		return props[i].X < props[j].X
	})
	objs := make([]tmjObject, len(props))
	for i, p := range props {
		objs[i] = tmjObject{ID: i + 1, Type: p.Type, X: p.X * tilePx, Y: p.Y * tilePx, Width: p.W * tilePx, Height: p.H * tilePx}
	}
	doc := tmjFile{
		Type: "map", Orientation: "orthogonal", RenderOrder: "right-down",
		Width: g.W, Height: g.H, TileWidth: tilePx, TileHeight: tilePx,
		NextLayerID: 4, NextObjectID: len(objs) + 1, Version: "1.10",
		Properties: []tmjProp{
			{Name: "name", Type: "string", Value: g.Name},
			{Name: "spawnX", Type: "int", Value: g.SpawnX},
			{Name: "spawnY", Type: "int", Value: g.SpawnY},
			{Name: "theme", Type: "string", Value: g.Theme},
		},
		Layers: []tmjLayer{
			{ID: 1, Name: "collision", Type: "tilelayer", Width: g.W, Height: g.H, Data: coll, Opacity: 1, Visible: true},
			{ID: 2, Name: "ground", Type: "tilelayer", Width: g.W, Height: g.H, Data: g.ground, Opacity: 1, Visible: true},
			{ID: 3, Name: "props", Type: "objectgroup", Objects: objs, Opacity: 1, Visible: true},
		},
		Tilesets: []struct{}{},
	}
	b, err := json.Marshal(doc)
	if err != nil {
		return err
	}
	return os.WriteFile(path, append(b, '\n'), 0o644)
}
