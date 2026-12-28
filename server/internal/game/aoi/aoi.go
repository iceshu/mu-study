// Package aoi is a cell-grid interest manager. Each cell is 16 tiles on a
// side; an entity sees the 5x5 cells around its own (viewCells = 2).
package aoi

import "sort"

const cellSize = 16

// viewCells is the view radius in cells. The client camera shows about 32
// tiles around the hero, so a 3x3 grid (as little as 16 tiles) despawned
// monsters that were still on screen. 2 cells keeps at least 32 tiles.
const viewCells = 2

type cell struct{ x, y int }

// Grid tracks entity ids by tile position.
type Grid struct {
	cells map[cell]map[int64]struct{}
	pos   map[int64]cell
}

// New returns an empty grid with 16-tile cells.
func New() *Grid {
	return &Grid{
		cells: make(map[cell]map[int64]struct{}),
		pos:   make(map[int64]cell),
	}
}

// Add inserts id at a tile. Adding an id that is already present moves it
// without reporting entered/left; use Move for that.
func (g *Grid) Add(id int64, x, y int) {
	if g == nil {
		return
	}
	if _, ok := g.pos[id]; ok {
		g.Remove(id)
	}
	c := tileCell(x, y)
	set := g.cells[c]
	if set == nil {
		set = make(map[int64]struct{})
		g.cells[c] = set
	}
	set[id] = struct{}{}
	g.pos[id] = c
}

// Remove deletes id. Removing an unknown id is a no-op.
func (g *Grid) Remove(id int64) {
	if g == nil {
		return
	}
	c, ok := g.pos[id]
	if !ok {
		return
	}
	delete(g.pos, id)
	set := g.cells[c]
	delete(set, id)
	if len(set) == 0 {
		delete(g.cells, c)
	}
}

// Move updates id's tile and reports entities that entered or left its 9-grid.
// The lists do not include id itself. A move that stays inside the same cell
// returns two empty slices. Unknown ids return empty slices and are not added.
func (g *Grid) Move(id int64, x, y int) (entered, left []int64) {
	entered = []int64{}
	left = []int64{}
	if g == nil {
		return entered, left
	}
	old, ok := g.pos[id]
	if !ok {
		return entered, left
	}
	next := tileCell(x, y)
	if old == next {
		return entered, left
	}
	before := g.neighborSet(old)
	delete(g.cells[old], id)
	if len(g.cells[old]) == 0 {
		delete(g.cells, old)
	}
	set := g.cells[next]
	if set == nil {
		set = make(map[int64]struct{})
		g.cells[next] = set
	}
	set[id] = struct{}{}
	g.pos[id] = next
	after := g.neighborSet(next)
	for other := range after {
		if other == id {
			continue
		}
		if _, ok := before[other]; !ok {
			entered = append(entered, other)
		}
	}
	for other := range before {
		if other == id {
			continue
		}
		if _, ok := after[other]; !ok {
			left = append(left, other)
		}
	}
	sort.Slice(entered, func(i, j int) bool { return entered[i] < entered[j] })
	sort.Slice(left, func(i, j int) bool { return left[i] < left[j] })
	return entered, left
}

// Neighbors9 returns every entity within viewCells cells of the cell that
// contains (x, y), including an entity standing on (x, y) itself.
func (g *Grid) Neighbors9(x, y int) []int64 {
	if g == nil {
		return []int64{}
	}
	set := g.neighborSet(tileCell(x, y))
	ids := make([]int64, 0, len(set))
	for id := range set {
		ids = append(ids, id)
	}
	sort.Slice(ids, func(i, j int) bool { return ids[i] < ids[j] })
	return ids
}

func (g *Grid) neighborSet(c cell) map[int64]struct{} {
	out := make(map[int64]struct{})
	for dy := -viewCells; dy <= viewCells; dy++ {
		for dx := -viewCells; dx <= viewCells; dx++ {
			for id := range g.cells[cell{c.x + dx, c.y + dy}] {
				out[id] = struct{}{}
			}
		}
	}
	return out
}

func tileCell(x, y int) cell {
	return cell{divFloor(x, cellSize), divFloor(y, cellSize)}
}

func divFloor(a, b int) int {
	q := a / b
	if a < 0 && a%b != 0 {
		q--
	}
	return q
}
