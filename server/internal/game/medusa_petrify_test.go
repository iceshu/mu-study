package game

import (
	"mirserver/internal/proto"
	"testing"
	"time"
)

func TestMedusaPetrify(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		now := time.Now()
		hero := &Entity{ID: w.allocID(), Kind: "player", Class: classMage, Level: 1, X: 50, Y: 55}
		applyClassBase(nil, hero)
		w.recompute(hero, true)
		hero.MP = 1000
		hero.MaxMP = 1000
		grantLearned(hero, 203, 1)
		w.entities[hero.ID] = hero
		w.grid.Add(hero.ID, hero.X, hero.Y)
		boss := &Entity{ID: w.allocID(), Kind: "monster", HP: 1000, X: 50, Y: 50}
		w.entities[boss.ID] = boss
		outside := &Entity{ID: w.allocID(), Kind: "player", HP: 100, X: 50, Y: 56}
		dead := &Entity{ID: w.allocID(), Kind: "player", HP: 0, Dead: true, X: 50, Y: 51}
		w.entities[outside.ID] = outside
		w.entities[dead.ID] = dead
		gaze := &PetrifyGazeTpl{IntervalSec: 12, TriggerRange: 6, Radius: 5, DurationSec: 2}
		w.tickPetrifyGaze(boss, gaze, now)
		w.tickPetrifyGaze(boss, gaze, now.Add(12*time.Second-time.Nanosecond))
		if !hero.PetrifiedUntil.IsZero() {
			t.Fatal("cast before full interval")
		}
		cast := now.Add(12 * time.Second)
		w.tickPetrifyGaze(boss, gaze, cast)
		if !petrified(hero, cast) || !outside.PetrifiedUntil.IsZero() || !dead.PetrifiedUntil.IsZero() {
			t.Fatal("radius/living filter")
		}
		b := w.attrSyncAt(hero, cast.Add(500*time.Millisecond)).Buffs
		if len(b) != 1 || b[0].SkillID != proto.PetrifySkillID || b[0].RemainMs != 1500 {
			t.Fatalf("buffs: %+v", b)
		}
		path := []Point{{X: 51, Y: 55}}
		if ok, _ := hero.acceptMove(w, path, cast); ok {
			t.Fatal("petrified move accepted")
		}
		for _, id := range []int{0, 203} {
			if ok, _, _, _ := w.tryAttack(hero, boss.ID, id, cast); ok {
				t.Fatal("petrified attack accepted")
			}
		}
		if hero.MP != 1000 || !hero.LastAttack.IsZero() {
			t.Fatal("rejection spent resources")
		}
		// Item use uses the real clock; temporarily put expiry in that clock's future.
		saved := hero.PetrifiedUntil
		hero.PetrifiedUntil = time.Now().Add(time.Hour)
		if ok, msg, _ := w.tryUseItem(hero, 1); ok || msg != "" {
			t.Fatal("item rejection not silent")
		}
		hero.PetrifiedUntil = saved
		end := cast.Add(2 * time.Second)
		if ok, msg := hero.acceptMove(w, path, end); !ok {
			t.Fatalf("move after expiry: %s", msg)
		}
		if ok, msg, _, _ := w.tryAttack(hero, 0, 203, end); !ok {
			t.Fatalf("skill after expiry: %s", msg)
		}
		w.expirePetrify(end)
		if !hero.PetrifiedUntil.IsZero() {
			t.Fatal("expiry not cleared")
		}
		// Normal attacks work again against an adjacent live monster.
		boss.X, boss.Y = 51, 55
		w.grid.Add(boss.ID, boss.X, boss.Y)
		if ok, msg, _, _ := w.tryAttack(hero, boss.ID, 0, end.Add(2*time.Second)); !ok {
			t.Fatalf("attack after expiry: %s", msg)
		}
		hero.PetrifiedUntil = end.Add(time.Hour)
		boss.NextGaze = cast
		w.tickPetrifyGaze(boss, gaze, cast)
		if !hero.PetrifiedUntil.Equal(end.Add(time.Hour)) {
			t.Fatal("refresh shortened existing CC")
		}
		w.killPlayer(hero, nil, end)
		if !hero.PetrifiedUntil.IsZero() {
			t.Fatal("death retained petrify")
		}
		w.revivePlayer(hero)
		if !hero.PetrifiedUntil.IsZero() {
			t.Fatal("revive retained petrify")
		}
		return nil
	})
}
