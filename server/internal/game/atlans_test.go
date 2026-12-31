package game

import (
	"fmt"
	"path/filepath"
	"testing"

	"mirserver/internal/conf"
)

func TestAtlansRealm(t *testing.T) {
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
	zone := r.World("atlans")
	if zone == nil {
		t.Fatal("missing shared map")
	}
	callWorld(t, r.World("lorencia"), func(w *World) error {
		e := &Entity{ID: 1, X: 53, Y: 63}
		initPlayer(e)
		e.Level, e.Gold = 100, 5000
		found := false
		for _, dest := range w.talkResult(e, 4).Teleports {
			if dest.MapID == "atlans" && dest.MinLevel == 100 && dest.Fee == 5000 {
				found = true
			}
		}
		if !found {
			return fmt.Errorf("missing town destination")
		}
		if _, to := w.travel(e, "atlans", 10000); to != nil {
			return fmt.Errorf("travel before discovery")
		}
		e.visit("atlans")
		if res, to := w.travel(e, "atlans", 10000); !res.Moved || to != zone {
			return fmt.Errorf("travel after discovery: %+v", res)
		}
		return nil
	})
	callWorld(t, zone, func(w *World) error {
		x, y := w.terrain.Spawn()
		if x != 32 || y != 10 || !w.inSafeZone(x, y) || !w.terrain.IsWalkable(x, y) || w.terrain.IsWalkable(24, 17) {
			return fmt.Errorf("incorrect arrival or reef")
		}
		hero := &Entity{ID: 1, X: x, Y: y, Level: 100}
		back := false
		for _, dest := range w.talkResult(hero, 9301).Teleports {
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
		if live != 25 {
			return fmt.Errorf("live monsters: %d", live)
		}
		for _, s := range c.Spawns {
			if s.Map != "atlans" {
				continue
			}
			m := c.Monsters[s.TplID]
			if m.Boss || m.Level < 100 || m.Level > 107 || m.RespawnSec < 25 || m.RespawnSec > 30 {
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
		return nil
	})
}
