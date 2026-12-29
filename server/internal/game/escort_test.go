package game

import (
	gamemap "mirserver/internal/game/map"
	"path/filepath"
	"sync/atomic"
	"testing"
	"time"
)

func escortFixture(t *testing.T) (*World, *Entity, time.Time) {
	t.Helper()
	terrain, err := gamemap.Load(filepath.Join(moduleRoot(t), "configs/maps/lorencia.tmj"))
	if err != nil {
		t.Fatal(err)
	}
	w := newWorld("lorencia", terrain, nil, discardLog(), new(atomic.Int64))
	w.safe = [][4]int{{39, 44, 60, 65}}
	w.content = loadTestContent(t)
	w.realm = &Realm{parties: newPartyBook()}
	w.rnd = alwaysLow
	e := &Entity{ID: 500, AccountID: 500, Kind: "player", Level: 70, X: 50, Y: 53, Gold: 3000}
	w.entities[e.ID] = e
	return w, e, time.Date(2026, 12, 30, 8, 0, 0, 0, time.UTC)
}

func TestEscortRouteAmbushParty(t *testing.T) {
	w, e, now := escortFixture(t)
	p := *e
	p.ID++
	p.AccountID++
	p.Gold = 0
	w.entities[p.ID] = &p
	b := w.realm.parties
	if b.invite(e, &p, now) != "" || b.accept(&p, e, w.mapID, now) != "" {
		t.Fatal("party")
	}
	for _, action := range []string{"refresh", "refresh", "accept"} {
		if msg := w.escortAction(e, action, now); msg != "" {
			t.Fatal(msg)
		}
	}
	r := w.escorts[e.ID]
	if e.Gold != 0 || r.tier != 3 || w.escortAction(e, "accept", now) == "" {
		t.Fatal("offer")
	}
	for i := 0; i < 100 && w.escorts[e.ID] != nil; i++ {
		now = now.Add(time.Second)
		w.tickMove(1)
		c := r.cart
		e.X, e.Y = c.X, c.Y
		p.X, p.Y = c.X, c.Y
		if !w.IsWalkable(c.X, c.Y) {
			t.Fatal("route")
		}
		was := len(r.raiders) > 0
		w.tickEscorts(now)
		if was {
			for _, id := range r.raiders {
				m := w.entities[id]
				if !m.escortRaider || m.SpawnIdx != -1 {
					t.Fatal("bandit")
				}
				w.killMonster(m, nil, now)
			}
		}
	}
	s := w.content.Escort
	if r.wave != 3 || r.cart.HP != s.HP-8*s.Damage || r.cart.X != s.X || r.cart.Y != s.Y || len(w.entities) != 2 || len(w.escorts) != 0 {
		t.Fatal(r)
	}
	gold := s.Gold * 3 * r.cart.HP / s.HP
	if e.Gold != gold || p.Gold != gold/2 || e.Exp != s.Exp*3*r.cart.HP/s.HP || p.Exp != e.Exp/2 || bagCount(e, tplBless) != 5 || bagCount(&p, tplBless) != 2 || p.ach.EscortShares != 1 {
		t.Fatal(e.Gold, p.Gold, e.Exp, p.Exp)
	}
	p.ach.EscortShares = s.Cap
	if _, ok := w.escortReward(&p, r, now, true); ok {
		t.Fatal("helper cap")
	}
}

func TestEscortFailureCaps(t *testing.T) {
	w, e, now := escortFixture(t)
	e.X = 80
	if w.escortAction(e, "accept", now) == "" {
		t.Fatal("remote accept")
	}
	e.X = 50
	for i := 0; i < w.content.Escort.Cap; i++ {
		e.Y = 53
		if msg := w.escortAction(e, "accept", now); msg != "" {
			t.Fatal(msg)
		}
		r := w.escorts[e.ID]
		e.Y = 82
		w.tickEscorts(now.Add(time.Second))
		if r.step != 0 {
			t.Fatal("abandoned cart moved")
		}
		if i == 0 {
			for j := 0; j < 90 && w.escorts[e.ID] != nil; j++ {
				now = now.Add(time.Second)
				w.tickMove(1)
				e.Y = r.cart.Y
				w.tickEscorts(now)
			}
			if r.cart.HP != 0 {
				t.Fatal("cart survived")
			}
		} else {
			now = r.end
			w.tickEscorts(now)
		}
		if len(w.entities) != 1 || len(w.escorts) > 0 || e.Gold != 3000 || e.Exp != 0 {
			t.Fatal("failure cleanup")
		}
	}
	if w.escortAction(e, "accept", now) == "" || w.escortAction(e, "refresh", now) == "" {
		t.Fatal("daily cap")
	}
	e.Y = 53
	if msg := w.escortAction(e, "accept", now.Add(24*time.Hour)); msg != "" {
		t.Fatal(msg)
	}
}
