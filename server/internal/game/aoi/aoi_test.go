package aoi

import "testing"

func TestNeighbors9IncludesSelf(t *testing.T) {
	g := New()
	if ids := g.Neighbors9(0, 0); len(ids) != 0 {
		t.Fatalf("empty grid = %v", ids)
	}
	g.Add(1, 8, 8)
	g.Add(2, -24, 8) // cell (-2, 0), on the edge of the 5x5 view of (0, 0)
	g.Add(3, 56, 8)  // cell (3, 0), three cells away
	g.Add(4, 8, 20) // cell (0, 1)
	got := g.Neighbors9(8, 8)
	if !sameIDs(got, []int64{1, 2, 4}) {
		t.Fatalf("neighbors = %v", got)
	}
}

func TestMoveCrossCellAndSameCell(t *testing.T) {
	g := New()
	g.Add(1, 8, 8)
	g.Add(2, -24, 8)
	g.Add(3, 56, 8)
	g.Add(4, 8, 20)

	entered, left := g.Move(1, 15, 15) // still cell (0, 0)
	if len(entered) != 0 || len(left) != 0 {
		t.Fatalf("same cell entered=%v left=%v", entered, left)
	}
	if !sameIDs(g.Neighbors9(15, 15), []int64{1, 2, 4}) {
		t.Fatalf("neighbors after same-cell move = %v", g.Neighbors9(15, 15))
	}

	entered, left = g.Move(1, 24, 8) // cell (0, 0) -> (1, 0)
	if !sameIDs(entered, []int64{3}) {
		t.Fatalf("entered = %v", entered)
	}
	if !sameIDs(left, []int64{2}) {
		t.Fatalf("left = %v", left)
	}
	if !sameIDs(g.Neighbors9(24, 8), []int64{1, 3, 4}) {
		t.Fatalf("neighbors after cross = %v", g.Neighbors9(24, 8))
	}

	g.Remove(1)
	if !sameIDs(g.Neighbors9(24, 8), []int64{3, 4}) {
		t.Fatalf("after remove = %v", g.Neighbors9(24, 8))
	}
	entered, left = g.Move(1, 0, 0)
	if len(entered) != 0 || len(left) != 0 {
		t.Fatalf("move of unknown id entered=%v left=%v", entered, left)
	}
}

func sameIDs(got, want []int64) bool {
	if len(got) != len(want) {
		return false
	}
	for i := range want {
		if got[i] != want[i] {
			return false
		}
	}
	return true
}
