package game

import (
	"mirserver/internal/store"
	"testing"
	"time"
)

func TestSiegeEnginesAndForwardWave(t *testing.T) {
	a := guildWar{cfg: siegeCfg(t)}
	a.reset(time.Now())
	a.running = true
	a.bids = []store.SiegeBid{{ID: 1}, {ID: 2}}
	a.publish()
	p := &Entity{AccountID: 9, Name: "archer", warGuild: 1, X: 24, Y: 40}
	q := &Entity{AccountID: 2, Name: "guard", warGuild: 2, X: 24, Y: 40}
	now := a.start.Add(time.Second)
	for _, bad := range []Entity{{warGuild: 3, X: 24, Y: 40}, {warGuild: 1, X: 24, Y: 40, Dead: true}, {warGuild: 1, X: 40, Y: 40}} {
		a.build(&bad, "ballista", now)
	}
	a.build(p, "catapult", a.end)
	a.build(p, "spoof", now)
	if len(a.engines) != 0 {
		t.Fatal("invalid build")
	}
	f := &a.flags[0]
	f.Owner = 2
	a.flags[1].Owner = 2
	if x, y := a.respawn(2); x != 24 || y != 40 {
		t.Fatal("forward wave")
	}
	a.build(p, "catapult", now)
	a.build(p, "ballista", now)
	r := a.report(p, now)
	if r.Engine == nil || r.Engine.Kind != "catapult" || r.Wave != 14 {
		t.Fatal(r)
	}
	for range 3 {
		a.step(nil)
	}
	if f.HP != 100 || r.Engine.Build != 3 {
		t.Fatal("premature fire or mutable report")
	}
	for range 3 {
		a.step(nil)
	}
	if f.HP != 40 || a.rally(2) != -1 || !a.hasGate(2) {
		t.Fatal("damaged gate")
	}
	for range 2 {
		a.step(nil)
	}
	if f.HP != 0 || f.Owner != 0 || a.flags[1].Owner != 0 || len(a.engines) != 0 || a.merit[9] != 10 {
		t.Fatal("breach", f)
	}
	for range a.cfg.Capture {
		a.step([]*Entity{q})
	}
	if f.Owner != 2 || f.HP != 100 || a.mvp != 2 || a.merit[2] != 20 {
		t.Fatal("capture", f)
	}
	a.step([]*Entity{p, q})
	if a.rally(2) != -1 {
		t.Fatal("contested rally")
	}
	f.HP = 45
	a.build(q, "catapult", now)
	a.build(q, "ballista", now)
	a.build(p, "ballista", now)
	a.step(nil)
	a.step(nil)
	if f.HP != 50 || a.rally(2) != -1 {
		t.Fatal("simultaneous volleys", f)
	}
	a.step(nil)
	if a.rally(2) != 0 {
		t.Fatal("repaired gate")
	}
	a.award(9, 6)
	if a.mvp != 2 {
		t.Fatal("tie break")
	}
	a.reset(a.end)
	if a.mvp != 0 || len(a.engines) != 0 || len(a.merit) != 0 {
		t.Fatal("week leak")
	}
}
