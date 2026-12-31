package game

import (
	"context"
	"fmt"
	"testing"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/store"
)

func TestTrialSurvival(t *testing.T) {
	r := eventRealm(t)
	home := r.World("lorencia")
	sess := &net.Session{}
	r.mu.Lock()
	r.route[sess.ID()] = home
	r.mu.Unlock()
	callWorld(t, home, func(w *World) error {
		e := eventPlayer(w, "runner", 50, 55)
		e.sess = sess
		w.bySession[sess.ID()] = e.ID
		if msg, ok := w.trialAction(e, "enter"); !ok {
			return fmt.Errorf("entry: %s", msg)
		}
		return nil
	})
	r.mu.Lock()
	arena := r.route[sess.ID()]
	r.mu.Unlock()
	callWorld(t, arena, func(w *World) error {
		e := w.playerOf(sess)
		run := w.trial
		if !w.instance || run == nil || run.wave != 1 || run.player != e.ID {
			return fmt.Errorf("bad admission")
		}
		c := run.cfg
		base := w.content.Monsters[c.Mob]
		if _, ok := w.trialAction(e, "enter"); ok {
			return fmt.Errorf("nested instance")
		}
		for wave := 1; wave <= 3; wave++ {
			if run.wave != wave || len(run.alive) != c.Count {
				return fmt.Errorf("wave %d did not start", wave)
			}
			gold, exp := e.Gold, e.Exp
			for id := range run.alive {
				m := w.entities[id]
				scale := 100 + (wave-1)*c.Attack
				if m.TargetID != e.ID || m.MaxHP != base.HP*(100+(wave-1)*c.HP)/100 || m.Atk != base.Atk*scale/100 || w.towerStats(base).DamageMax != base.DamageMax*scale/100 {
					return fmt.Errorf("scaling wave %d", wave)
				}
				if e.Gold != gold || e.Exp != exp || e.trialBest != wave-1 {
					return fmt.Errorf("partial wave payout")
				}
				w.killMonster(m, e, time.Now())
				trialKill(w, m, e)
			}
			if e.Gold != gold+wave*c.Gold || e.Exp < exp+wave*c.Exp || e.trialBest != wave {
				return fmt.Errorf("reward wave %d gold %d exp %d record %d", wave, e.Gold, e.Exp, e.trialBest)
			}
			w.tickTrial(run.next.Add(-time.Millisecond))
			if run.wave != wave {
				return fmt.Errorf("skipped break")
			}
			w.tickTrial(run.next)
		}
		w.killPlayer(e, nil, time.Now())
		w.revivePlayer(e)
		return nil
	})
	r.mu.Lock()
	_, live := r.instances[arena]
	back := r.route[sess.ID()] == home
	r.mu.Unlock()
	if live || !back {
		t.Fatal("death did not retire trial")
	}
	callWorld(t, home, func(w *World) error {
		if w.playerOf(sess).trialBest != 3 {
			return fmt.Errorf("lost best on return")
		}
		return nil
	})
}

func TestTrialBestSQLite(t *testing.T) {
	db, err := store.OpenSQLite(context.Background(), t.TempDir()+"/trial.db")
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	a, err := db.Create(context.Background(), "trial", "test", 1)
	if err != nil {
		t.Fatal(err)
	}
	w := &World{content: loadTestContent(t), players: db, log: discardLog()}
	c := w.content.Trial
	e := &Entity{ID: 1, Kind: "player", Name: "runner", AccountID: a.ID, Level: 30}
	w.entities = map[int64]*Entity{1: e}
	e.trialBest = 100
	w.trial = &trialRun{cfg: c, wave: 120, player: 1, alive: map[int64]bool{2: true, 3: true}}
	trialKill(w, &Entity{ID: 2}, e)
	if w.trialSeasonBoard(a.ID, time.Now())["me"].(trialPlace).Rank != 0 {
		t.Fatal("partial wave ranked")
	}
	best := 0
	for _, wave := range []int{2, 101, 1} {
		w.trial = &trialRun{cfg: c, wave: wave, player: 1, alive: map[int64]bool{2: true}}
		trialKill(w, &Entity{ID: 2}, e)
		best = max(best, wave)
		if got := w.trialSeasonBoard(a.ID, time.Now())["me"].(trialPlace).Wave; got != best {
			t.Fatal("monthly best", got)
		}
	}
	loaded := &Entity{AccountID: a.ID}
	if ok, err := w.loadPlayerInto(loaded); !ok || err != nil || loaded.trialBest != 101 || loaded.Gold != (c.Cap+3)*c.Gold || loaded.tower.Best != 0 {
		t.Fatal(err, loaded.trialBest, loaded.Gold)
	}
}
