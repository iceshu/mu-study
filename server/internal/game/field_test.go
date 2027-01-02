package game

import (
	"context"
	"fmt"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/conf"
	"mirserver/internal/net"
	"mirserver/internal/store"
)

func TestFieldSites(t *testing.T) {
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
	bits := map[uint]bool{}
	for _, m := range maps {
		s, ok := caveSites[m.Def.ID]
		if m.Def.Instance {
			if ok {
				t.Error(m.Def.ID)
			}
			continue
		}
		x, y := m.Terrain.Spawn()
		_, reachable := m.Terrain.FindPath(x, y, s.x, s.y)
		w := World{safe: m.Def.Safe}
		mob := c.Monsters[s.mob]
		local := false
		for _, g := range c.Spawns {
			if g.Map == m.Def.ID && g.TplID == s.mob {
				local = true
			}
		}
		if !ok || bits[s.index] || s.index >= 32 || !reachable || w.inSafeZone(s.x, s.y) || !monsterFights(mob) || mob.Boss || !local {
			t.Errorf("bad cave %s %+v reachable=%t local=%t", m.Def.ID, s, reachable, local)
		}
		bits[s.index] = true
	}
}

func TestFieldCaveRun(t *testing.T) {
	r := eventRealm(t)
	home := r.World("lorencia")
	sess := &net.Session{}
	r.mu.Lock()
	r.route[sess.ID()] = home
	r.mu.Unlock()
	now := time.Now()
	callWorld(t, home, func(w *World) error {
		e := eventPlayer(w, "solo", 50, 55)
		e.sess = sess
		w.bySession[sess.ID()] = e.ID
		if w.enterCave(e, now) == "" {
			return fmt.Errorf("remote entry")
		}
		s := caveSites[w.mapID]
		w.grid.Remove(e.ID)
		e.X, e.Y = s.x, s.y
		w.grid.Add(e.ID, e.X, e.Y)
		if msg := w.enterCave(e, now); msg != "" {
			return fmt.Errorf("entry: %s", msg)
		}
		return nil
	})
	r.mu.Lock()
	arena := r.route[sess.ID()]
	r.mu.Unlock()
	callWorld(t, arena, func(w *World) error {
		e := w.playerOf(sess)
		run := w.cave
		if run == nil || !w.instance || len(run.guards) != 3 || w.claimCave(e, now) == "" {
			return fmt.Errorf("bad admission")
		}
		for id := range run.guards {
			m := w.entities[id]
			if !w.IsWalkable(m.X, m.Y) {
				return fmt.Errorf("blocked guard")
			}
			w.killMonster(m, e, now)
		}
		if e.ach.Kills != 0 || len(w.drops) > 0 || len(run.guards) != 0 {
			return fmt.Errorf("farmable guards")
		}
		w.claimCave(e, run.end)
		if run.paid {
			return fmt.Errorf("late claim")
		}
		w.claimCave(e, now)
		w.claimCave(e, now)
		if !run.paid || bagCount(e, tplTreasure) != 1 || !run.site.cleared(e, now) || caveSites["noria"].cleared(e, now) || run.site.cleared(e, now.Add(24*time.Hour)) {
			return fmt.Errorf("bad daily settlement")
		}
		caveTick(w, run.end)
		return nil
	})
	callWorld(t, home, func(w *World) error {
		e := w.playerOf(sess)
		if e == nil || bagCount(e, tplTreasure) != 1 || !caveSites[w.mapID].cleared(e, now) {
			return fmt.Errorf("return lost progress")
		}
		return nil
	})
}

func TestFieldClaimAtomic(t *testing.T) {
	now := time.Now()
	db := store.NewMemory()
	w := World{content: loadTestContent(t), players: failingBagStore{db}, cave: &caveRun{site: caveSites["devias"], guards: map[int64]bool{}, end: now.Add(time.Minute)}}
	e := &Entity{ID: 1, AccountID: 1, Kind: "player", Level: 5}
	w.claimCave(e, now)
	if w.cave.paid || e.ach.CaveClears != 0 || bagCount(e, tplTreasure) != 0 {
		t.Fatal("failed save paid")
	}
	w.players = db
	w.claimCave(e, now)
	data, err := db.LoadPlayer(context.Background(), 1)
	if err != nil || data.Achievements.CaveClears != 4 || data.Achievements.CaveDay != dailyDate(now) {
		t.Fatal("missing clear", err)
	}
}

func TestFieldWeatherAndPrecision(t *testing.T) {
	r := eventRealm(t)
	callWorld(t, r.World("lorencia"), func(w *World) error {
		e := eventPlayer(w, "test", 25, 74)
		m := &Entity{Kind: "monster"}
		for i, want := range [][2]int{{120, 100}, {100, 120}, {110, 110}} {
			now := time.Unix(int64(i*skySeconds), 0)
			if w.weatherStrike(e, m, false, 100, now) != want[0] || w.weatherStrike(e, m, true, 100, now) != want[1] || w.weatherStrike(e, e, false, 100, now) != 100 || w.weatherStrike(m, e, true, 100, now) != 100 {
				return fmt.Errorf("bad phase %d", i)
			}
		}
		c := *w.content
		c.Treasure.Ambush = 0
		w.content = &c
		for i, want := range []int{c.Treasure.Gold * 3 / 2, c.Treasure.Gold} {
			e.ach.Treasure = store.Treasure{Map: w.mapID, X: e.X + i, Y: e.Y, Stage: 1, Stages: 1}
			before := e.Gold
			msg, _ := w.digTreasure(e, time.Now())
			if e.Gold-before != want {
				return fmt.Errorf("precision %d: %s", i, msg)
			}
		}
		return nil
	})
}
