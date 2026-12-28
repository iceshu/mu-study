package game

import (
	"encoding/json"
	"math"
	"testing"

	"mirserver/internal/proto"
)

func TestMoveResultRecoverySnapshot(t *testing.T) {
	e := &Entity{ID: 42, X: 50, Y: 55, Path: []Point{{X: 49, Y: 55}, {X: 51, Y: 56}, {X: 52, Y: 56}}, PathIdx: 1, Speed: 8, frac: math.Sqrt2 / 2}
	for _, ok := range []bool{true, false} {
		r := e.moveResult(123, ok, "test")
		if r.Seq != 123 || r.EntityID != 42 || r.OK != ok || *r.Tile != (proto.Point{X: 50, Y: 55}) {
			t.Fatalf("bad identity/tile: %+v", r)
		}
		if math.Abs(r.Position.X-50.5) > 1e-9 || math.Abs(r.Position.Y-55.5) > 1e-9 {
			t.Fatalf("fraction lost: %+v", r.Position)
		}
		if len(r.Path) != 2 || r.Path[0] != (proto.Point{X: 51, Y: 56}) {
			t.Fatalf("not remaining path: %+v", r.Path)
		}
		b, err := json.Marshal(r)
		if err != nil {
			t.Fatal(err)
		}
		var legacy struct {
			OK  bool   `json:"ok"`
			Msg string `json:"msg"`
		}
		if err := json.Unmarshal(b, &legacy); err != nil || legacy.OK != ok || legacy.Msg != "test" {
			t.Fatalf("not additive: %s %v", b, err)
		}
	}
	if e.PathIdx != 1 || e.frac != math.Sqrt2/2 || e.X != 50 {
		t.Fatal("snapshot mutated movement")
	}
}

func TestMoveResultStoppedRecovery(t *testing.T) {
	e := &Entity{ID: 42, X: 3, Y: 4, Path: []Point{{X: 3, Y: 4}}, PathIdx: 1}
	r := e.moveResult(9, false, "invalid path")
	if len(r.Path) != 0 || r.Position.X != 3 || r.Position.Y != 4 {
		t.Fatalf("bad stopped recovery: %+v", r)
	}
}
