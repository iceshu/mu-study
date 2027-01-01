package game

import (
	"math/rand/v2"
	"path/filepath"
	"sync/atomic"
	"testing"
	"time"

	gamemap "mirserver/internal/game/map"
)

func TestCatchOdds(t *testing.T) {
	r := FishingConfig{Levelup: 4, ChestPct: 4}
	f := Entity{}.ach.Fishing
	if got := r.catchOdds(f); got != [4]int{5280, 2880, 1248, 192} {
		t.Fatalf("base odds: %v", got)
	}
	f.Catches, f.Rod = 4, 1
	if got := r.catchOdds(f); got != [4]int{4896, 2880, 1248, 576} {
		t.Fatalf("boosted odds: %v", got)
	}
	r.ChestPct = 100
	if got := r.catchOdds(f); got != [4]int{} {
		t.Fatalf("chest only: %v", got)
	}
}

func TestFishingHint(t *testing.T) {
	w := newWorld("karutan", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	for _, tc := range []struct{ x, y, index, distance int }{{66, 51, 2, 2}, {15, 45, 1, 4}, {40, 49, 1, 28}} {
		e := &Entity{X: tc.x, Y: tc.y}
		i, d := w.fishingHint(e)
		if i != tc.index || d != tc.distance || (d <= fishingRadius) != (w.fishingSpot(e) >= 0) {
			t.Errorf("%+v: spot %d, distance %d", tc, i, d)
		}
	}
	w.mapID = "elsewhere"
	if i, d := w.fishingHint(&Entity{X: 52, Y: 55}); i != 0 || d != -1 {
		t.Fatalf("off-map hint: %d %d", i, d)
	}
}

func TestFishing(t *testing.T) {
	w := newWorld("lorencia", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	w.rnd = rand.New(rand.NewPCG(43, 17))
	r := &w.content.Fishing
	for _, p := range r.Spots {
		m, err := gamemap.Load(filepath.Join(moduleRoot(t), "configs/maps", p.Map+".tmj"))
		if err != nil {
			t.Fatal(err)
		}
		x, y := m.Spawn()
		reachable := false
		for dx := -2; dx <= 2; dx++ {
			for dy := -2; dy <= 2; dy++ {
				if m.IsWalkable(p.X+dx, p.Y+dy) {
					if _, ok := m.FindPath(x, y, p.X+dx, p.Y+dy); ok {
						reachable = true
					}
				}
			}
		}
		if !reachable {
			t.Errorf("unreachable %v", p)
		}
	}
	r.ChestPct = 0
	r.Cap = 3
	r.Levelup = 1
	e := &Entity{Kind: "player", Gold: 5000}
	now := time.Date(2026, 1, 1, 2, 0, 0, 0, time.UTC)
	do := func(a string, at time.Time) string { return w.fish(e, fishingRequest{Action: a}, at) }
	do("cast", now)
	if !e.cast.end.IsZero() {
		t.Fatal("remote cast")
	}
	e.X, e.Y = 52, 55
	do("cast", now)
	c := e.cast
	do("reel", c.open.Add(-1))
	do("reel", c.open)
	do("cast", c.end)
	do("reel", e.cast.end)
	if e.ach.Fishing.Catches != 0 {
		t.Fatal("early, replay or late")
	}
	do("cast", now.Add(time.Minute))
	do("reel", e.cast.open)
	f := e.ach.Fishing
	if f.Catches != 1 || r.level(f) != 2 {
		t.Fatal(f)
	}
	do("cast", now.Add(2*time.Minute))
	if !e.cast.end.IsZero() || e.ach.Fishing.Used != 3 {
		t.Fatal("cap")
	}
	do("upgrade", now)
	if e.ach.Fishing.Rod != 1 || e.Gold != 5000-r.Upgrade {
		t.Fatal("upgrade")
	}
	seen := [4]bool{}
	for range 5000 {
		i, g := w.rollFish(f)
		s := r.Species[i]
		if g < s.Min || g > s.Max {
			t.Fatal(i, g)
		}
		seen[i] = true
	}
	for i, ok := range seen {
		if !ok {
			t.Fatal(i)
		}
		if f.Stock[i] > 0 {
			e.ach.Fishing.Stock[i]++
			before := e.Gold
			w.fish(e, fishingRequest{"sell", i + 1}, now)
			w.fish(e, fishingRequest{"cook", i + 1}, now)
			if e.Gold != before+r.Species[i].Price || e.ach.Fishing.Stock[i] != 0 || w.content.Farm.foodMultiplier(e, now, 1) <= 1 || f.Best[i] < r.Species[i].Min {
				t.Fatal("fish use")
			}
		}
	}
	r.ChestPct = 100
	before := e.Gold
	do("cast", now.Add(24*time.Hour))
	do("reel", e.cast.open)
	if e.Gold != before+r.ChestGold || e.ach.Fishing.Used != 1 {
		t.Fatal("chest/reset")
	}
}
