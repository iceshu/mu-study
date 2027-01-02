package game

import (
	"fmt"
	"path/filepath"
	"testing"

	"mirserver/internal/conf"
)

type regionFixture struct {
	id                     string
	gate, fee, guide       int
	spawnX, spawnY         int
	wallX, wallY           int
	maxLevel, live         int
	elites, bosses         int
	minRespawn, maxRespawn int
}

func TestAtlansRealm(t *testing.T) {
	testSharedRegion(t, regionFixture{
		id: "atlans", gate: 100, fee: 5000, guide: 9301,
		spawnX: 32, spawnY: 10, wallX: 24, wallY: 17,
		maxLevel: 107, live: 25, minRespawn: 25, maxRespawn: 30,
	})
}

func TestTarkanRealm(t *testing.T) {
	testSharedRegion(t, regionFixture{
		id: "tarkan", gate: 120, fee: 7000, guide: 9401,
		spawnX: 12, spawnY: 32, wallX: 18, wallY: 27,
		maxLevel: 129, live: 25, minRespawn: 20, maxRespawn: 25,
	})
}

func TestKanturuRuinsRealm(t *testing.T) {
	testSharedRegion(t, regionFixture{
		id: "kanturu_ruins", gate: 160, fee: 10000, guide: 9601,
		spawnX: 32, spawnY: 73, wallX: 32, wallY: 40,
		maxLevel: 180, live: 24, elites: 2, bosses: 1, minRespawn: 30, maxRespawn: 600,
	})
}

func TestIcarusRealm(t *testing.T) {
	testSharedRegion(t, regionFixture{
		id: "icarus", gate: 140, fee: 9000, guide: 9501,
		spawnX: 36, spawnY: 80, wallX: 33, wallY: 71,
		maxLevel: 147, live: 25, minRespawn: 30, maxRespawn: 30,
	})
}

func testSharedRegion(t *testing.T, want regionFixture) {
	id, gate, fee := want.id, want.gate, want.fee
	root := moduleRoot(t)
	cfg, err := conf.Load(filepath.Join(root, "configs/server.yaml"))
	if err != nil {
		t.Fatal(err)
	}
	maps, err := LoadMaps(cfg.Maps, root)
	if err != nil {
		t.Fatal(err)
	}
	c := loadTestContent(t)
	r, err := NewRealm(RealmOptions{Maps: maps, DefaultMap: cfg.DefaultMap, Content: c, Log: discardLog()})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(r.Stop)
	zone := r.World(id)
	if zone == nil {
		t.Fatal("missing shared map")
	}
	callWorld(t, r.World("lorencia"), func(w *World) error {
		e := &Entity{ID: 1, X: 53, Y: 63}
		initPlayer(e)
		e.Level, e.Gold = gate, fee
		found := false
		for _, dest := range w.talkResult(e, 4).Teleports {
			if dest.MapID == id && dest.MinLevel == gate && dest.Fee == fee {
				found = true
			}
		}
		if !found {
			return fmt.Errorf("missing town destination")
		}
		if _, to := w.travel(e, id, 10000); to != nil {
			return fmt.Errorf("travel before discovery")
		}
		e.visit(id)
		if res, to := w.travel(e, id, 10000); !res.Moved || to != zone {
			return fmt.Errorf("travel after discovery: %+v", res)
		}
		return nil
	})
	callWorld(t, zone, func(w *World) error {
		x, y := w.terrain.Spawn()
		if x != want.spawnX || y != want.spawnY || !w.inSafeZone(x, y) || !w.terrain.IsWalkable(x, y) || w.terrain.IsWalkable(want.wallX, want.wallY) {
			return fmt.Errorf("incorrect arrival or wall")
		}
		hero := &Entity{ID: 1, X: x, Y: y, Level: gate}
		back := false
		for _, dest := range w.talkResult(hero, want.guide).Teleports {
			if dest.MapID == "lorencia" && dest.Fee == 0 {
				back = true
			}
		}
		if !back {
			return fmt.Errorf("no free return NPC")
		}
		live := 0
		for _, e := range w.entities {
			if e.Kind == "monster" {
				live++
			}
		}
		if live != want.live {
			return fmt.Errorf("live monsters: %d", live)
		}
		groups, elites, bosses := 0, 0, 0
		for _, s := range c.Spawns {
			if s.Map != id {
				continue
			}
			groups++
			m := c.Monsters[s.TplID]
			if m.Boss {
				bosses += s.Count
			} else if m.Rank == "elite" {
				elites += s.Count
			}
			if m.Level < gate || m.Level > want.maxLevel || m.RespawnSec < want.minRespawn || m.RespawnSec > want.maxRespawn {
				return fmt.Errorf("bad template %d", s.TplID)
			}
			for y := s.Y - s.Radius; y <= s.Y+s.Radius; y++ {
				for x := s.X - s.Radius; x <= s.X+s.Radius; x++ {
					if !w.terrain.IsWalkable(x, y) || w.inSafeZone(x, y) {
						return fmt.Errorf("bad spawn %d,%d", x, y)
					}
				}
			}
		}
		if elites != want.elites || bosses != want.bosses {
			return fmt.Errorf("elite/boss counts %d/%d", elites, bosses)
		}
		if groups != 9 {
			return fmt.Errorf("spawn groups: %d", groups)
		}
		return nil
	})
}
