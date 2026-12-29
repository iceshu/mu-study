package game

import (
	"fmt"
	"testing"
	"time"

	"mirserver/internal/conf"
)

func TestEventWindow(t *testing.T) {
	d := EventDef{EverySec: 100, OffsetSec: 10, OpenSec: 20, DurationSec: 30}
	origin := time.Unix(1_700_000_000, 0)
	at := func(s int) time.Time { return origin.Add(secs(s)) }
	cases := []struct {
		now, opens int
		state      string
	}{
		{0, 10, "closed"},   // before the first run
		{15, 10, "open"},    // entrance open
		{35, 10, "running"}, // started at 30, ends at 60
		{60, 110, "closed"}, // over; the next run opens at 110
		{125, 110, "open"},
	}
	for _, c := range cases {
		opens, starts, ends := d.window(origin, at(c.now))
		if !opens.Equal(at(c.opens)) || !starts.Equal(at(c.opens+20)) || !ends.Equal(at(c.opens+50)) {
			t.Fatalf("t=%d window %v %v %v", c.now, opens.Sub(origin), starts.Sub(origin), ends.Sub(origin))
		}
		if got := windowState(opens, starts, ends, at(c.now)); got != c.state {
			t.Fatalf("t=%d state %s, want %s", c.now, got, c.state)
		}
	}
}

func eventRealm(t *testing.T) *Realm {
	t.Helper()
	maps, err := LoadMaps([]conf.MapDef{
		{ID: "lorencia", Path: "configs/maps/lorencia.tmj"},
		{ID: "bloodcastle", Path: "configs/maps/bloodcastle.tmj", Instance: true},
		{ID: "devilsquare", Path: "configs/maps/devilsquare.tmj", Instance: true},
	}, moduleRoot(t))
	if err != nil {
		t.Fatal(err)
	}
	r, err := NewRealm(RealmOptions{Maps: maps, DefaultMap: "lorencia", Content: loadTestContent(t), Log: discardLog()})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(r.Stop)
	return r
}

// eventPlayer is a player inside an instance with no session: rewards and
// scores land on it, it just cannot be sent home.
func eventPlayer(w *World, name string, x, y int) *Entity {
	e := &Entity{ID: w.allocID(), Name: name, Kind: "player", X: x, Y: y, Speed: tilePerSec}
	initPlayer(e)
	e.Level = 30
	w.recompute(e, true)
	w.entities[e.ID] = e
	w.grid.Add(e.ID, x, y)
	return e
}

func firstMonster(w *World, tpls ...int) *Entity {
	var best *Entity
	for _, e := range w.entities {
		if e.Kind != "monster" || e.Dead {
			continue
		}
		for _, tpl := range tpls {
			if e.TplID == tpl && (best == nil || e.ID < best.ID) {
				best = e
			}
		}
	}
	return best
}

// TestBloodCastleRun walks one run: the gate holds the corridor until the
// kill goal, the gate opens the row and brings the boss, the boss unlocks
// the crystal, and the crystal breaker gets the extra jewels.
func TestBloodCastleRun(t *testing.T) {
	r := eventRealm(t)
	def := EventDef{ID: "bloodcastle", Name: "血色城堡", Kind: kindBloodCastle, Map: "bloodcastle", Kills: 3, LingerSec: 60}
	var s *eventScript
	start := time.Now()
	inst, err := r.CreateInstance("bloodcastle", func(w *World) { s = newEventScript(w, def, start, start.Add(time.Hour)) })
	if err != nil {
		t.Fatal(err)
	}
	deadline := time.Now().Add(3 * time.Second)
	for {
		ready := false
		callWorld(t, inst, func(w *World) error {
			ready = s.phase == "kill" && firstMonster(w, bcWaveTpls...) != nil
			return nil
		})
		if ready {
			break
		}
		if time.Now().After(deadline) {
			t.Fatal("first wave never came")
		}
		time.Sleep(50 * time.Millisecond)
	}
	callWorld(t, inst, func(w *World) error {
		now := time.Now()
		hero := eventPlayer(w, "hero", 15, 48)
		mate := eventPlayer(w, "mate", 15, 47)
		if s.gate == nil || w.IsWalkable(15, bcGateRow) || !w.IsWalkable(15, bcGateRow-1) {
			return fmt.Errorf("gate row open before the gate falls")
		}
		if ok, msg, _, _ := w.tryAttack(hero, s.gate.ID, 0, now); ok || msg != msgInvalidTarget {
			return fmt.Errorf("gate hit before the goal: %v %s", ok, msg)
		}
		for range def.Kills {
			mob := firstMonster(w, bcWaveTpls...)
			if mob == nil {
				return fmt.Errorf("no wave monster")
			}
			w.killMonster(mob, hero, now)
		}
		if s.phase != "gate" || s.gate.Invulnerable {
			return fmt.Errorf("after kills phase=%s gate locked=%v", s.phase, s.gate.Invulnerable)
		}
		w.killMonster(s.gate, hero, now)
		if s.phase != "boss" || !w.IsWalkable(15, bcGateRow) || s.boss == nil || !s.crystal.Invulnerable {
			return fmt.Errorf("after gate phase=%s open=%v boss=%v", s.phase, w.IsWalkable(15, bcGateRow), s.boss != nil)
		}
		w.killMonster(s.boss, mate, now)
		if s.phase != "crystal" || s.crystal.Invulnerable {
			return fmt.Errorf("after boss phase=%s", s.phase)
		}
		w.killMonster(s.crystal, hero, now)
		if !hero.ach.CastleWon {
			return fmt.Errorf("castle win did not unlock personal sweep")
		}
		if s.phase != "over" || s.result != "win" {
			return fmt.Errorf("after crystal phase=%s result=%s", s.phase, s.result)
		}
		if bagCount(hero, tplBless) != 1 || bagCount(hero, tplSoul) != 1 || bagCount(hero, tplChaos) != 1 || hero.Gold != bcWinGold {
			return fmt.Errorf("breaker reward gold=%d jewels=%d/%d/%d", hero.Gold, bagCount(hero, tplBless), bagCount(hero, tplSoul), bagCount(hero, tplChaos))
		}
		if bagCount(mate, tplBless) != 1 || bagCount(mate, tplSoul) != 0 {
			return fmt.Errorf("party reward bless=%d soul=%d", bagCount(mate, tplBless), bagCount(mate, tplSoul))
		}
		return nil
	})
}

// TestBloodCastleTimesOut fails the run when time is up.
func TestBloodCastleTimesOut(t *testing.T) {
	r := eventRealm(t)
	def := EventDef{ID: "bloodcastle", Name: "血色城堡", Kind: kindBloodCastle, Map: "bloodcastle", Kills: 3, LingerSec: 60}
	var s *eventScript
	past := time.Now().Add(-time.Minute)
	inst, err := r.CreateInstance("bloodcastle", func(w *World) { s = newEventScript(w, def, past, past.Add(time.Second)) })
	if err != nil {
		t.Fatal(err)
	}
	deadline := time.Now().Add(3 * time.Second)
	for {
		result := ""
		callWorld(t, inst, func(w *World) error { result = s.result; return nil })
		if result == "fail" {
			return
		}
		if time.Now().After(deadline) {
			t.Fatalf("result %q", result)
		}
		time.Sleep(50 * time.Millisecond)
	}
}

// TestDevilSquareRanks pays by kill score: first gets three jewels,
// second two, everyone exp and gold per point, the boss counts ten.
func TestDevilSquareRanks(t *testing.T) {
	r := eventRealm(t)
	def := EventDef{ID: "devilsquare", Name: "恶魔广场", Kind: kindDevilSquare, Map: "devilsquare", LingerSec: 60}
	var s *eventScript
	start := time.Now()
	inst, err := r.CreateInstance("devilsquare", func(w *World) { s = newEventScript(w, def, start, start.Add(time.Hour)) })
	if err != nil {
		t.Fatal(err)
	}
	time.Sleep(300 * time.Millisecond)
	callWorld(t, inst, func(w *World) error {
		now := time.Now()
		if s.phase != "fight" {
			return fmt.Errorf("phase %s", s.phase)
		}
		a := eventPlayer(w, "a", 20, 10)
		b := eventPlayer(w, "b", 21, 10)
		for range 2 {
			w.killMonster(firstMonster(w, dsWaveTpls...), a, now)
		}
		w.killMonster(firstMonster(w, dsWaveTpls...), b, now)
		boss := w.spawnMonster(dsBossTpl, dsBossAt.X, dsBossAt.Y, -1, 0)
		w.killMonster(boss, b, now)
		s.finish(w, now)
		// b: 1 + 10 = 11 points, first. a: 2 points, second.
		if a.ach.SquareBest != 2 || b.ach.SquareBest != 11 {
			return fmt.Errorf("personal square sweep records: %d %d", a.ach.SquareBest, b.ach.SquareBest)
		}
		if s.result != "done" || bagCount(b, tplChaos) != 1 || bagCount(a, tplSoul) != 1 || bagCount(a, tplChaos) != 0 {
			return fmt.Errorf("ranking result=%s b chaos=%d a soul=%d a chaos=%d", s.result, bagCount(b, tplChaos), bagCount(a, tplSoul), bagCount(a, tplChaos))
		}
		if b.Gold != 11*dsGoldPer || a.Gold != 2*dsGoldPer {
			return fmt.Errorf("gold a=%d b=%d", a.Gold, b.Gold)
		}
		return nil
	})
}
