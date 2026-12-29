package game

import (
	"sync/atomic"
	"testing"
	"time"
)

func TestRace(t *testing.T) {
	w := newWorld("lorencia", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	e := &Entity{ID: 1, Name: "Wolf", Kind: "player", Class: 1, Level: 1, X: 50, Y: 55, HP: 100}
	w.entities[1] = e
	now := time.Date(2026, 6, 1, 10, 0, 0, 0, shanghai)
	if w.startRace(e, now) == "" {
		t.Fatal("on foot")
	}
	e.mounts.Owned = 1
	e.mounts.Equipped = 1
	w.ride(e, 1)
	c := w.content.Race
	gate := func(i, ms int) {
		e.X, e.Y = c.Route[i][0], c.Route[i][1]
		w.tickRace(e, now.Add(time.Duration(ms)*time.Millisecond))
	}
	for i, tier := range c.Tiers {
		if msg := w.startRace(e, now); msg != "" {
			t.Fatal(msg)
		}
		if w.startRace(e, now) == "" {
			t.Fatal("restart")
		}
		gate(2, 200)
		if e.race.next != 1 {
			t.Fatal("skipped gate")
		}
		before := e.Gold
		for j := 1; j < len(c.Route); j++ {
			gate(j, j*tier.MS/(len(c.Route)-1))
		}
		if e.race != nil || e.Gold != before+tier.Gold || e.ach.Race.Used != i+1 || e.ach.Race.BestMS != c.Tiers[0].MS || e.ach.Race.Splits[1] != 1900 {
			t.Fatal(e.ach.Race, e.Gold)
		}
		now = now.Add(time.Minute)
	}
	var restored Entity
	w.applyPlayerData(&restored, w.snapshotPlayer(e))
	if restored.ach.Race != e.ach.Race {
		t.Fatal("save")
	}
	if w.startRace(e, now) == "" {
		t.Fatal("daily cap")
	}
	now = now.AddDate(0, 0, 1)
	before := e.Gold
	if w.startRace(e, now) != "" || e.ach.Race.Used != 1 {
		t.Fatal("reset")
	}
	gate(0, 60001)
	if e.race != nil || e.Gold != before {
		t.Fatal("timeout")
	}
	if w.startRace(e, now) != "" {
		t.Fatal("start")
	}
	w.dismount(e)
	if e.race != nil {
		t.Fatal("dismount")
	}
}
func TestRaceBoard(t *testing.T) {
	b := raceBoard([]rankCandidate{{Name: "B", RaceMS: 12}, {Name: "A", RaceMS: 12}, {Name: "C", RaceMS: 10}, {Name: "D"}})
	if len(b) != 3 || b[0].Name != "C" || b[1].Name != "A" {
		t.Fatal(b)
	}
}
