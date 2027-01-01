package game

import (
	"fmt"
	"strings"
	"testing"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

func TestEncounterWaves(t *testing.T) {
	r := eventRealm(t)
	start := time.Now()
	for _, kind := range []string{kindBloodCastle, kindDevilSquare} {
		d := EventDef{ID: kind, Kind: kind, EverySec: 1800, OpenSec: 180, DurationSec: 600, Kills: 25}
		slot := newEventManager(r, []EventDef{d}, start).schedule(start).Events[0]
		callWorld(t, r.World("lorencia"), func(w *World) error {
			_, tpl, ok := w.findNPC(slot.NpcID)
			if !ok || tpl.EventID != kind || slot.Preview == "" {
				return fmt.Errorf("bad entry %+v: %s", slot, tpl.EventID)
			}
			return nil
		})
		a, err := r.CreateInstance(kind, nil)
		if err != nil {
			t.Fatal(err)
		}
		callWorld(t, a, func(w *World) error {
			s := newEventScript(w, d, start, start.Add(time.Minute))
			s.tick(w, start)
			s.tick(w, start)
			tpls, interval := dsWaveTpls, 10*time.Second
			if kind == kindBloodCastle {
				tpls, interval = bcWaveTpls, 15*time.Second
			}
			m := firstMonster(w, tpls...)
			total := w.countMonsters()
			if m == nil || !m.frenzied || s.encounter().NextWaveAt != start.Add(interval).UnixMilli() || !strings.Contains(s.encounter().Warning, "疾行") {
				return fmt.Errorf("first wave %s", kind)
			}
			w.killMonster(m, nil, start)
			s.tick(w, start.Add(interval-1))
			if w.countMonsters() != total-1 {
				return fmt.Errorf("early refill")
			}
			s.tick(w, start.Add(interval))
			if w.countMonsters() != total || s.wave != 2 {
				return fmt.Errorf("late refill")
			}
			fast := false
			for _, e := range w.entities {
				if strings.Contains(e.Name, "疾行") && e.Speed > float64(w.content.Monsters[e.TplID].Speed) {
					fast = true
				}
			}
			if !fast {
				return fmt.Errorf("missing fast elite")
			}
			if kind == kindBloodCastle {
				s.phase = "gate"
				w.killMonster(s.gate, nil, start)
			} else {
				s.tick(w, start.Add(30*time.Second))
			}
			boss := s.boss
			before := w.countMonsters()
			boss.HP = boss.MaxHP/2 + 1
			w.OnDamage(w, nil, boss, 1)
			if s.phaseTwo {
				return fmt.Errorf("early phase")
			}
			boss.HP--
			w.OnDamage(w, nil, boss, 1)
			w.OnDamage(w, nil, boss, 1)
			if !s.phaseTwo || kind == kindBloodCastle && w.countMonsters() != before+2 || kind == kindDevilSquare && !boss.frenzied {
				return fmt.Errorf("half HP %s", kind)
			}
			return nil
		})
	}
}

func TestTowerReinforcementAndRepeat(t *testing.T) {
	r := eventRealm(t)
	home := r.World("lorencia")
	sess := &net.Session{}
	route := func() *World { r.mu.Lock(); defer r.mu.Unlock(); return r.route[sess.ID()] }
	r.mu.Lock()
	r.route[sess.ID()] = home
	r.mu.Unlock()
	callWorld(t, home, func(w *World) error {
		e := eventPlayer(w, "hero", 50, 55)
		e.sess = sess
		w.bySession[sess.ID()] = e.ID
		if _, ok := w.towerAction(e, proto.TowerRequest{Action: "enter"}); !ok {
			return fmt.Errorf("enter")
		}
		return nil
	})
	arena := route()
	callWorld(t, arena, func(w *World) error {
		e := w.playerOf(sess)
		run := w.tower
		at := run.nextWave
		req := proto.TowerRequest{Action: "repeat"}
		if _, ok := w.towerAction(e, req); ok {
			return fmt.Errorf("repeated live wave")
		}
		w.OnTick(w, at.Add(-1))
		if run.remaining != 4 {
			return fmt.Errorf("early spawn")
		}
		w.OnTick(w, at)
		w.OnTick(w, at.Add(time.Minute))
		if run.remaining != 5 {
			return fmt.Errorf("extra spawn")
		}
		for f := 1; f <= 5; f++ {
			w.startFloor(e)
			if f == 5 {
				b := run.boss
				b.HP = b.MaxHP / 2
				w.OnDamage(w, e, b, 1)
				if !b.frenzied {
					return fmt.Errorf("boss not enraged")
				}
			}
			for _, m := range w.entities {
				if m.Kind == "monster" {
					w.killMonster(m, e, time.Now())
				}
			}
			if !run.nextWave.IsZero() {
				return fmt.Errorf("stale deadline")
			}
		}
		req.Fee = 1
		if _, ok := w.towerAction(e, req); ok {
			return fmt.Errorf("wrong fee accepted")
		}
		req.Fee = 0
		if msg, ok := w.towerAction(e, req); !ok {
			return fmt.Errorf("repeat: %s", msg)
		}
		return nil
	})
	if route() == arena {
		t.Fatal("old instance reused")
	}
	callWorld(t, route(), func(w *World) error {
		e := w.playerOf(sess)
		if e.tower.Used != 2 || e.tower.Best != 5 || w.tower.floor != 1 {
			return fmt.Errorf("repeat progress")
		}
		return nil
	})
}
