// Package gamemap loads Tiled collision maps and finds paths on them.
// The directory is named map; the package cannot be called map because that
// word is a Go keyword.
package gamemap

import (
	"encoding/json"
	"fmt"
	"os"
	"strconv"
)

// Point is an integer tile coordinate. X grows east, Y grows south.
type Point struct {
	X int
	Y int
}

// Map is a finite orthogonal tile map with one collision layer.
// A tile value of 0 is walkable. Any other value blocks movement.
type Map struct {
	width  int
	height int
	tileW  int
	tileH  int
	tiles  []int
	spawnX int
	spawnY int
}

// Width returns the map width in tiles.
func (m *Map) Width() int { return m.width }

// Height returns the map height in tiles.
func (m *Map) Height() int { return m.height }

// TileWidth returns the Tiled tile width in pixels.
func (m *Map) TileWidth() int { return m.tileW }

// TileHeight returns the Tiled tile height in pixels.
func (m *Map) TileHeight() int { return m.tileH }

// IsWalkable reports whether the tile can be entered.
// Coordinates outside the map are not walkable.
func (m *Map) IsWalkable(x, y int) bool {
	if m == nil || x < 0 || y < 0 || x >= m.width || y >= m.height {
		return false
	}
	return m.tiles[y*m.width+x] == 0
}

// Spawn returns the walkable spawn tile. A map without both spawnX and
// spawnY keeps the newbie default (32, 32).
func (m *Map) Spawn() (x, y int) {
	if m == nil {
		return 0, 0
	}
	if m.IsWalkable(m.spawnX, m.spawnY) {
		return m.spawnX, m.spawnY
	}
	return 0, 0
}

type tiledFile struct {
	Width      int          `json:"width"`
	Height     int          `json:"height"`
	TileWidth  int          `json:"tilewidth"`
	TileHeight int          `json:"tileheight"`
	Layers     []tiledLayer `json:"layers"`
	Properties []tiledProp  `json:"properties"`
}

type tiledProp struct {
	Name  string `json:"name"`
	Type  string `json:"type"`
	Value any    `json:"value"`
}

type tiledLayer struct {
	Name   string `json:"name"`
	Type   string `json:"type"`
	Width  int    `json:"width"`
	Height int    `json:"height"`
	Data   []int  `json:"data"`
}

// Load reads a Tiled JSON (.tmj) map from path.
func Load(path string) (*Map, error) {
	b, err := os.ReadFile(path)
	if err != nil {
		return nil, fmt.Errorf("read map: %w", err)
	}
	return Parse(b)
}

// Parse decodes a Tiled JSON document. The collision layer must be named
// "collision" and its data length must be width*height.
func Parse(b []byte) (*Map, error) {
	var doc tiledFile
	if err := json.Unmarshal(b, &doc); err != nil {
		return nil, fmt.Errorf("parse map: %w", err)
	}
	if doc.Width <= 0 || doc.Height <= 0 {
		return nil, fmt.Errorf("parse map: invalid size %dx%d", doc.Width, doc.Height)
	}
	if doc.TileWidth <= 0 || doc.TileHeight <= 0 {
		return nil, fmt.Errorf("parse map: invalid tile size %dx%d", doc.TileWidth, doc.TileHeight)
	}
	var layer *tiledLayer
	for i := range doc.Layers {
		if doc.Layers[i].Name != "collision" {
			continue
		}
		if doc.Layers[i].Type != "" && doc.Layers[i].Type != "tilelayer" {
			continue
		}
		layer = &doc.Layers[i]
		break
	}
	if layer == nil {
		return nil, fmt.Errorf("parse map: collision layer not found")
	}
	if layer.Width != 0 && layer.Width != doc.Width {
		return nil, fmt.Errorf("parse map: collision width %d != %d", layer.Width, doc.Width)
	}
	if layer.Height != 0 && layer.Height != doc.Height {
		return nil, fmt.Errorf("parse map: collision height %d != %d", layer.Height, doc.Height)
	}
	want := doc.Width * doc.Height
	if len(layer.Data) != want {
		return nil, fmt.Errorf("parse map: collision data len %d != %d", len(layer.Data), want)
	}
	tiles := make([]int, len(layer.Data))
	copy(tiles, layer.Data)
	spawnX, spawnY := 32, 32
	if sx, okx := propInt(doc.Properties, "spawnX"); okx {
		if sy, oky := propInt(doc.Properties, "spawnY"); oky {
			spawnX, spawnY = sx, sy
		}
	}
	m := &Map{
		width:  doc.Width,
		height: doc.Height,
		tileW:  doc.TileWidth,
		tileH:  doc.TileHeight,
		tiles:  tiles,
		spawnX: spawnX,
		spawnY: spawnY,
	}
	if !m.IsWalkable(m.spawnX, m.spawnY) {
		x, y, ok := nearestWalkable(m, m.spawnX, m.spawnY)
		if !ok {
			return nil, fmt.Errorf("parse map: no walkable spawn")
		}
		m.spawnX, m.spawnY = x, y
	}
	return m, nil
}

func propInt(props []tiledProp, name string) (int, bool) {
	for _, p := range props {
		if p.Name != name || p.Value == nil {
			continue
		}
		switch v := p.Value.(type) {
		case float64:
			return int(v), true
		case string:
			n, err := strconv.Atoi(v)
			if err != nil {
				return 0, false
			}
			return n, true
		}
	}
	return 0, false
}

func nearestWalkable(m *Map, x, y int) (int, int, bool) {
	bestX, bestY := 0, 0
	best := 0
	found := false
	for ty := 0; ty < m.height; ty++ {
		for tx := 0; tx < m.width; tx++ {
			if !m.IsWalkable(tx, ty) {
				continue
			}
			d := chebyshev(cell{tx, ty}, cell{x, y})
			if !found || d < best || (d == best && (ty < bestY || (ty == bestY && tx < bestX))) {
				found = true
				best = d
				bestX, bestY = tx, ty
			}
		}
	}
	return bestX, bestY, found
}

func abs(v int) int {
	if v < 0 {
		return -v
	}
	return v
}
