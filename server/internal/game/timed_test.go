package game

import (
	"mirserver/internal/conf"
	gamemap "mirserver/internal/game/map"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

// Drive unstarted worlds synchronously; drain exactly the commands a live map receives.
func timedFixture(t *testing.T) (*timedManager, *World) {
	t.Helper()
	root := moduleRoot(t)
	defs, err := LoadTimed(filepath.Join(root, "configs/events.yaml"))
	if err != nil || len(defs) != 4 {
		t.Fatalf("config: %v %v", defs, err)
	}
	cfg, err := conf.Load(filepath.Join(root, "configs/server.yaml"))
	if err != nil {
		t.Fatal(err)
	}
	maps, err := LoadMaps(cfg.Maps, root)
	if err != nil {
		t.Fatal(err)
	}
	r := &Realm{defs: map[string]conf.MapDef{}, terrains: map[string]*gamemap.Map{}, worlds: map[string]*World{}, content: loadTestContent(t)}
	for _, a := range maps {
		id := a.Def.ID
		r.defs[id] = a.Def
		r.terrains[id] = a.Terrain
		w := newWorld(id, a.Terrain, nil, discardLog(), &r.ids)
		w.content = r.content
		w.realm = r
		r.worlds[id] = w
	}
	r.timed, err = newTimedManager(r, defs)
	if err != nil {
		t.Fatal(err)
	}
	return r.timed, r.World("lorencia")
}
func drainTimed(m *timedManager) {
	for _, w := range m.realm.worlds {
		for len(w.cmds) > 0 {
			(<-w.cmds)(w)
		}
	}
}
func TestTimedWindowsAndRewards(t *testing.T) {
	m, w := timedFixture(t)
	// Friday UTC 16:00 = Saturday in Shanghai.
	sat := time.Date(2026, 1, 2, 16, 0, 0, 0, time.UTC)
	for _, tc := range []struct{ minute, exp, loot int }{{-1, 1, 1}, {0, 1, 2}, {719, 1, 2}, {720, 2, 2}, {780, 1, 2}, {1140, 2, 2}, {1260, 1, 2}, {2879, 1, 2}, {2880, 1, 1}} {
		now := sat.Add(time.Duration(tc.minute) * time.Minute)
		m.tick(now)
		if w.timedMultiplier("exp") != tc.exp || w.timedMultiplier("loot") != tc.loot {
			t.Fatalf("at %v: %+v", now, m.snapshot(now))
		}
		for _, row := range m.snapshot(now).Rows {
			if row.NextMS <= now.UnixMilli() {
				t.Fatal(row)
			}
		}
		hero := &Entity{Kind: "player", Level: 60}
		w.grantExp(hero, 10)
		if hero.Exp != 10*tc.exp {
			t.Fatal(hero.Exp)
		}
		clear(w.drops)
		w.rollDrops(&Entity{TplID: 110}, nil, now)
		w.rollDrops(&Entity{TplID: 13}, nil, now)
		potions, gold := 0, 0
		for _, d := range w.drops {
			if d.TplID == 101 {
				potions += d.Count
			}
			if d.TplID == 0 && d.Count >= 50000 {
				gold = d.Count
			}
		}
		if potions != 5*tc.loot || gold != 50000*tc.loot {
			t.Fatalf("potions=%d gold=%d", potions, gold)
		}
	}
}
func TestTimedRushHuntAndAnnounceOnce(t *testing.T) {
	m, w := timedFixture(t)
	base := time.Date(2026, 1, 5, 12, 0, 0, 0, m.zone)
	step := func(min int) []string {
		out := m.tick(base.Add(time.Duration(min) * time.Minute))
		drainTimed(m)
		return out
	}
	step(0)
	if a := step(10); len(a) != 1 || !strings.Contains(a[0], "(") {
		t.Fatal(a)
	}
	n := 0
	for _, v := range m.realm.worlds {
		n += v.countTpl(110)
	}
	if n != 1 || w.content.Monsters[110].Speed <= w.content.Monsters[9].Speed {
		t.Fatal("hunt")
	}
	if len(step(25)) != 1 {
		t.Fatal("hunt end")
	}
	for _, v := range m.realm.worlds {
		if v.countTpl(110) != 0 {
			t.Fatal("leaked goblin")
		}
	}
	if len(step(30)) != 1 || len(step(30)) != 0 || len(step(31)) != 0 || w.countTpl(13) != 1 || w.countTpl(18) != 1 {
		t.Fatal("rush start")
	}
	if len(step(50)) != 1 || len(step(51)) != 0 || w.countMonsters() != 0 {
		t.Fatal("rush end")
	}
}
