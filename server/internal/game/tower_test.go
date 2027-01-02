package game

import (
	"context"
	"fmt"
	"testing"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestTowerVisit(t *testing.T) {
	r := eventRealm(t)
	home := r.World("lorencia")
	sess := &net.Session{}
	r.mu.Lock()
	r.route[sess.ID()] = home
	r.mu.Unlock()
	callWorld(t, home, func(w *World) error {
		e := eventPlayer(w, "solo", 50, 55)
		e.sess = sess
		e.Gold = w.content.Tower.Fee
		e.tower.Best = 108
		w.bySession[sess.ID()] = e.ID
		return nil
	})
	for i := 1; i <= 3; i++ {
		var arena *World
		callWorld(t, home, func(w *World) error {
			e := w.playerOf(sess)
			req := proto.TowerRequest{Action: "enter"}
			if i == 3 {
				if _, ok := w.towerAction(e, req); ok || e.tower.Used != 2 {
					return fmt.Errorf("allowed third free visit")
				}
				req.Fee = w.content.Tower.Fee
			}
			if msg, ok := w.towerAction(e, req); !ok {
				return fmt.Errorf("entry: %s", msg)
			}
			r.mu.Lock()
			arena = r.route[sess.ID()]
			r.mu.Unlock()
			return nil
		})
		callWorld(t, arena, func(w *World) error {
			e := w.playerOf(sess)
			if !w.instance || w.tower.floor != 101 || w.tower.remaining != 4 || e.tower.Used != i {
				return fmt.Errorf("bad admission")
			}
			if i == 3 && e.Gold != 0 {
				return fmt.Errorf("fee not paid: %d", e.Gold)
			}
			w.startFloor(e)
			if w.tower.floor != 101 {
				return fmt.Errorf("skipped live wave")
			}
			if i == 2 {
				w.killPlayer(e, nil, time.Now())
				w.revivePlayer(e)
			} else {
				w.towerAction(e, proto.TowerRequest{Action: "leave"})
			}
			return nil
		})
		r.mu.Lock()
		_, alive := r.instances[arena]
		back := r.route[sess.ID()] == home
		r.mu.Unlock()
		if alive || !back {
			t.Fatal("arena not retired")
		}
	}
}

func TestTowerFloors(t *testing.T) {
	r := eventRealm(t)
	a, err := r.CreateInstance(kindDevilSquare, nil)
	if err != nil {
		t.Fatal(err)
	}
	callWorld(t, a, func(w *World) error {
		c := w.content.Tower
		c.Gem = 0
		w.tower = &towerRun{cfg: c}
		w.OnKill = towerKill
		e := eventPlayer(w, "runner", 20, 7)
		for f := 1; f <= 100; f++ {
			w.startFloor(e)
			count := c.Wave
			if f%5 == 0 {
				count = 1
			}
			if w.tower.floor != f || w.tower.remaining != count {
				return fmt.Errorf("wave %d", f)
			}
			for _, m := range w.entities {
				if m.Kind != "monster" {
					continue
				}
				base := w.content.Monsters[m.TplID]
				if !w.IsWalkable(m.X, m.Y) || base.Boss != (f%5 == 0) || m.MaxHP != base.HP*(100+(f-1)*c.HPStep)/100 || m.Atk != base.Atk*(100+(f-1)*c.AttackStep)/100 {
					return fmt.Errorf("scaling %d", f)
				}
				w.killMonster(m, e, time.Now())
			}
			if e.tower.Best != f || w.tower.remaining != 0 {
				return fmt.Errorf("clear %d", f)
			}
		}
		w.startFloor(e)
		if w.tower.floor != 101 || w.tower.remaining != c.Wave {
			return fmt.Errorf("endless wave missing")
		}
		for _, m := range w.entities {
			if m.Kind == "monster" {
				base := w.content.Monsters[m.TplID]
				if m.MaxHP != base.HP*(100+100*c.HPStep)/100*125/100 {
					return fmt.Errorf("missing ironwall")
				}
			}
		}
		return nil
	})
}

func TestTowerPreview(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	c := w.content.Tower
	s := proto.TowerState{Best: 38, Affix: proto.Affix{Reward: 25}}
	w.towerEncounter(&s)
	g, xp := c.sweepYield(38)
	if s.SweepGold != g || s.SweepExp != xp || s.Milestone != 40 || s.MilestoneGold != c.Bonus*125/100 || s.GemPercent != c.Gem {
		t.Fatalf("lobby: %+v", s)
	}
	s = proto.TowerState{Best: towerTop, Swept: true}
	w.towerEncounter(&s)
	if s.SweepGold != 0 || s.SweepExp != 0 || s.Milestone != 110 || s.Entry != 101 || s.Depth.HP != 25 || s.PreviewGold != 101*c.Gold*105/100 {
		t.Fatalf("completed: %+v", s)
	}
	w.tower = &towerRun{cfg: c, floor: 39}
	s = proto.TowerState{Best: 39}
	w.towerEncounter(&s)
	if s.PreviewEnemy != w.content.Monsters[c.Bands[3].Boss].Name+" ×1" || s.PreviewGold != 40*c.Gold+c.Bonus || s.PreviewExp != 40*c.Exp || s.SweepGold != 0 {
		t.Fatalf("next boss: %+v", s)
	}
}

func TestTowerMilestoneSweepSQLite(t *testing.T) {
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, t.TempDir()+"/tower.db")
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	a, err := db.Create(ctx, "tower", "test", 1)
	if err != nil {
		t.Fatal(err)
	}
	w := &World{content: loadTestContent(t), players: db, log: discardLog()}
	c := w.content.Tower
	c.Gem = 100
	e := &Entity{Kind: "player", Name: "solo", AccountID: a.ID, Level: 30}
	for i := 1; i <= 2; i++ {
		w.tower = &towerRun{cfg: c, floor: 10, remaining: 1, affix: proto.Affix{Reward: 25}}
		towerKill(w, nil, e)
		if e.Gold != (c.Gold*10+c.Bonus)*125/100+(i-1)*(c.Gold*10*125/100) || e.Inv[0].TplID != tplBless || e.Inv[0].Count != i {
			t.Fatalf("milestone %d: %d %+v", i, e.Gold, e.Inv[0])
		}
	}
	w.tower = nil
	before := e.Gold
	req := proto.TowerRequest{Action: "sweep"}
	w.towerAction(e, req)
	loaded := &Entity{AccountID: a.ID}
	if ok, err := w.loadPlayerInto(loaded); !ok || err != nil || loaded.tower.Best != 10 || !loaded.tower.Swept || loaded.Gold != before+55*c.Gold*c.Sweep/100 {
		t.Fatal(err, loaded.tower, loaded.Gold)
	}
	w.towerAction(loaded, req)
	if loaded.Gold != e.Gold || loaded.Exp != e.Exp {
		t.Fatal("repeat sweep")
	}
	loaded.towerPrice(c, time.Now().Add(24*time.Hour))
	if loaded.tower.Swept || loaded.tower.Best != 10 {
		t.Fatal("day reset")
	}
}

func TestTowerRankIndependent(t *testing.T) {
	rows := buildTowerBoard([]rankCandidate{{Level: 200}, {Best: 3}, {Best: 7, Name: "b"}, {Best: 7, Name: "a"}})
	if len(rows) != 3 || rows[0].Name != "a" || rows[1].Rank != 1 || rows[2].Rank != 3 {
		t.Fatal(rows)
	}
}
