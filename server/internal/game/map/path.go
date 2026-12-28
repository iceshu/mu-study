package gamemap

// dirs8 is N/E/S/W plus the four diagonals.
var dirs8 = [8][2]int{
	{1, 0}, {-1, 0}, {0, 1}, {0, -1},
	{1, 1}, {1, -1}, {-1, 1}, {-1, -1},
}

type cell struct{ x, y int }

// FindPath returns an 8-connected walkable path from (sx, sy) to (tx, ty),
// including both endpoints. The goal must be walkable; otherwise ok is false.
// Diagonal steps are not allowed to cut corners between two blocked tiles.
func (m *Map) FindPath(sx, sy, tx, ty int) ([]Point, bool) {
	if m == nil || !m.IsWalkable(sx, sy) || !m.IsWalkable(tx, ty) {
		return nil, false
	}
	start := cell{sx, sy}
	goal := cell{tx, ty}
	if start == goal {
		return []Point{{X: sx, Y: sy}}, true
	}

	gScore := map[cell]int{start: 0}
	cameFrom := make(map[cell]cell)
	closed := make(map[cell]bool)
	open := []cell{start}
	limit := m.width * m.height * 8
	if limit < 1 {
		return nil, false
	}

	for steps := 0; len(open) > 0; steps++ {
		if steps > limit {
			return nil, false
		}
		bestI := 0
		bestF := gScore[open[0]] + chebyshev(open[0], goal)
		for i := 1; i < len(open); i++ {
			f := gScore[open[i]] + chebyshev(open[i], goal)
			if f < bestF {
				bestF = f
				bestI = i
			}
		}
		cur := open[bestI]
		open[bestI] = open[len(open)-1]
		open = open[:len(open)-1]
		if cur == goal {
			path := reconstruct(cameFrom, start, goal)
			if path == nil {
				return nil, false
			}
			return path, true
		}
		if closed[cur] {
			continue
		}
		closed[cur] = true
		for _, d := range dirs8 {
			nx, ny := cur.x+d[0], cur.y+d[1]
			if !m.IsWalkable(nx, ny) {
				continue
			}
			if d[0] != 0 && d[1] != 0 {
				if !m.IsWalkable(cur.x+d[0], cur.y) || !m.IsWalkable(cur.x, cur.y+d[1]) {
					continue
				}
			}
			next := cell{nx, ny}
			tentative := gScore[cur] + 1
			if old, ok := gScore[next]; ok && tentative >= old {
				continue
			}
			gScore[next] = tentative
			cameFrom[next] = cur
			if closed[next] {
				delete(closed, next)
			}
			open = append(open, next)
		}
	}
	return nil, false
}

func chebyshev(a, b cell) int {
	dx := abs(a.x - b.x)
	dy := abs(a.y - b.y)
	if dx > dy {
		return dx
	}
	return dy
}

func reconstruct(cameFrom map[cell]cell, start, goal cell) []Point {
	out := []Point{{X: goal.x, Y: goal.y}}
	cur := goal
	for cur != start {
		prev, ok := cameFrom[cur]
		if !ok {
			return nil
		}
		cur = prev
		out = append(out, Point{X: cur.x, Y: cur.y})
		if len(out) > len(cameFrom)+2 {
			return nil
		}
	}
	for i, j := 0, len(out)-1; i < j; i, j = i+1, j-1 {
		out[i], out[j] = out[j], out[i]
	}
	return out
}
