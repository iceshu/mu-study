package game

import (
	"testing"
	"time"

	"mirserver/internal/proto"
)

func TestDungeonMechanicsRules(t *testing.T) {
	c := loadTestContent(t)
	start := time.Unix(100, 0)
	d := dungeonRun{cfg: c.Dungeon, size: 1, average: 1, wave: 3, ends: start.Add(300 * time.Second)}
	for _, tc := range []struct {
		at    time.Duration
		grade string
		gold  int
	}{
		{90 * time.Second, "S", 1500}, {90*time.Second + time.Nanosecond, "A", 750}, {180 * time.Second, "A", 750}, {180*time.Second + time.Millisecond, "B", 250},
	} {
		_, r := d.rate(start.Add(tc.at))
		if r.Grade != tc.grade || r.Gold != tc.gold {
			t.Errorf("at %s: %+v", tc.at, r)
		}
	}
	d.spawnAt = start.Add(3 * time.Second)
	s := proto.DungeonState{}
	d.describe(&World{content: c}, &s, start.Add(time.Millisecond))
	if s.Stage != "守门将 · 黑熊" || s.SpawnIn != 3 {
		t.Fatalf("warning: %+v", s)
	}
	d.wave++
	if m := d.scale(MonsterTpl{HP: 100}); m.HP != 350 {
		t.Errorf("guard HP %d", m.HP)
	}
	m := *d.cfg.Mechanics
	m.TrapWarning = m.TrapInterval
	if m.validate(d.cfg) == nil {
		t.Fatal("overlapping warnings allowed")
	}
	m = *d.cfg.Mechanics
	m.Ratings[1].Seconds = m.Ratings[0].Seconds
	if m.validate(d.cfg) == nil {
		t.Fatal("invalid rating order allowed")
	}
}
