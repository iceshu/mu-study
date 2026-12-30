package game

import (
	"fmt"
	"testing"
	"time"

	"mirserver/internal/net"
)

func TestSecretAdmissionAndTimer(t *testing.T) {
	r := eventRealm(t)
	home := r.World("lorencia")
	s := &net.Session{}
	r.mu.Lock()
	r.route[s.ID()] = home
	r.mu.Unlock()
	var arena *World
	callWorld(t, home, func(w *World) error {
		e := eventPlayer(w, "solo", 50, 55)
		e.sess = s
		w.bySession[s.ID()] = e.ID
		if w.enterSecret(e, 2) == "" {
			return fmt.Errorf("entered without key")
		}
		copy := *w.content
		copy.Secret.Drop = 100
		w.content = &copy
		w.dropSecretKey(e)
		if w.enterSecret(e, 4) == "" || e.secret.Keys != 1 {
			return fmt.Errorf("bad tier charged key")
		}
		if msg := w.enterSecret(e, 2); msg != "" {
			return fmt.Errorf("entry: %s", msg)
		}
		r.mu.Lock()
		arena = r.route[s.ID()]
		r.mu.Unlock()
		return nil
	})
	callWorld(t, arena, func(w *World) error {
		e := w.playerOf(s)
		run := w.secret
		w.dropSecretKey(e)
		if !w.instance || e.secret.Keys != 0 || run.left != 6 {
			return fmt.Errorf("bad private admission")
		}
		m := firstMonster(w, run.cfg.Mob)
		base := w.content.Monsters[run.cfg.Mob]
		if run.affix.Name == "" || m.MaxHP != base.HP*2*(100+run.affix.HP)/100 || m.Atk != base.Atk*150/100*(100+run.affix.Attack)/100 || run.tier.scale(base).DamageMax != base.DamageMax*150/100 {
			return fmt.Errorf("affix not applied")
		}
		secretTick(w, run.end.Add(-time.Millisecond))
		if w.playerOf(s) == nil {
			return fmt.Errorf("early timeout")
		}
		run.left = 1
		w.secretKill(e, run.end)
		if e.secret.Best != 0 || run.left != 1 {
			return fmt.Errorf("late clear paid")
		}
		secretTick(w, run.end)
		return nil
	})
	r.mu.Lock()
	defer r.mu.Unlock()
	if _, ok := r.instances[arena]; ok || r.route[s.ID()] != home {
		t.Fatal("timeout failed to retire instance")
	}
}

func TestSecretClear(t *testing.T) {
	r := eventRealm(t)
	a, err := r.CreateInstance(kindDevilSquare, nil)
	if err != nil {
		t.Fatal(err)
	}
	callWorld(t, a, func(w *World) error {
		e := eventPlayer(w, "runner", 20, 7)
		c := w.content.Secret
		now := time.Now()
		w.secret = &secretRun{cfg: c, affix: w.content.weeklyAffix(time.Now()), tier: c.Tiers[2], level: 3}
		w.startSecret(e, now)
		before := e.Gold
		for _, m := range w.entities {
			if m.Kind == "monster" {
				w.killMonster(m, e, now)
			}
		}
		w.secretKill(e, now)
		gems := 0
		for _, it := range bagItems(e) {
			if it.TplID == tplBless {
				gems += it.Count
			}
		}
		if e.secret.Best != 3 || w.secret.left != 0 || e.Gold-before != 4500*(100+w.secret.affix.Reward)/100 || gems != 3 {
			return fmt.Errorf("bad clear %+v, gold %d gems %d", e.secret, e.Gold-before, gems)
		}
		e.secret.Keys = 2
		e.secretWeek(now.AddDate(0, 0, 7))
		if e.secret.Best != 0 || e.secret.Keys != 2 {
			return fmt.Errorf("weekly rollover")
		}
		return nil
	})
}
