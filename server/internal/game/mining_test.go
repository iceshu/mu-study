package game

import (
	"math/rand/v2"
	"path/filepath"
	"sync/atomic"
	"testing"
	"time"

	gamemap "mirserver/internal/game/map"
	"mirserver/internal/store"
)

func TestMining(t *testing.T) {
	w := newWorld("lorencia", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	w.rnd = rand.New(rand.NewPCG(44, 11))
	r := &w.content.Mining
	for _, p := range r.Nodes {
		terrain, err := gamemap.Load(filepath.Join(moduleRoot(t), "configs/maps", p.Map+".tmj"))
		if err != nil {
			t.Fatal(err)
		}
		x, y := terrain.Spawn()
		if _, ok := terrain.FindPath(x, y, p.X, p.Y); !ok {
			t.Fatalf("unreachable node %v", p)
		}
	}
	now := time.Date(2026, 1, 1, 15, 59, 0, 0, time.UTC)
	e := &Entity{Kind: "player", X: 46, Y: 57, Gold: r.Upgrade}
	other := *e
	nodes := w.miningNodes(e, now)
	if len(nodes) != 4 || nodes[3]["herb"] != true || nodes[0]["near"] != true || nodes[0]["wait"] != int64(0) {
		t.Fatal(nodes)
	}
	claim := miningRequest{Action: "mine", ID: 1}
	r.Cap = 1
	r.Levelup = 1
	w.mine(e, miningRequest{Action: "mine", ID: 2}, now)
	w.mine(e, miningRequest{Action: "mine", ID: 4}, now)
	if e.ach.Mining.Mined != 0 {
		t.Fatal("remote claim")
	}
	e.AccountID = 1
	w.players = failingBagStore{store.NewMemory()}
	w.mine(e, claim, now)
	if e.ach.Mining != (store.Mining{}) || len(w.oreReady) != 0 {
		t.Fatal("failed save consumed node or stamina")
	}
	w.players = nil
	w.mine(e, claim, now)
	w.mine(&other, claim, now)
	if other.ach.Mining.Mined != 0 || e.ach.Mining.Mined != 1 || w.miningNodes(e, now)[0]["wait"] != int64(r.Respawn) {
		t.Fatal("first come")
	}
	ready := now.Add(time.Duration(r.Respawn) * time.Second)
	w.mine(e, claim, ready)
	w.mine(&other, claim, ready)
	if e.ach.Mining.Mined != 1 || other.ach.Mining.Mined != 1 {
		t.Fatal("stamina or respawn")
	}
	e.X, e.Y = 52, 65
	now = now.Add(time.Minute)
	w.mine(e, miningRequest{Action: "mine", ID: 3}, now)
	if e.ach.Mining.Mined != 1 {
		t.Fatal("tier gate")
	}
	w.mine(e, miningRequest{Action: "upgrade", ID: 0}, now)
	w.mine(e, miningRequest{Action: "mine", ID: 3}, now)
	if e.Gold != 0 || e.ach.Mining.Mined != 2 || e.ach.Mining.Stock[1] < 2 {
		t.Fatal("upgrade or midnight reset")
	}
	w.mapID = "devias"
	for tier := 1; tier <= 3; tier++ {
		p := r.Nodes[tier+2]
		e.X, e.Y = p.X, p.Y
		e.ach.Mining.Pick = tier - 1
		for i := 0; i < 50; i++ {
			now = now.Add(24 * time.Hour)
			if e.ach.Mining.Wear == pickLife(e.ach.Mining) {
				e.Gold = repairCost(e.ach.Mining)
				w.mine(e, miningRequest{Action: "repair"}, now)
			}
			before := e.ach.Mining.Stock
			w.mine(e, miningRequest{Action: "mine", ID: tier + 3}, now)
			delta := e.ach.Mining.Stock[tier-1] - before[tier-1]
			if delta < tier || delta > tier+2 || e.ach.Mining.Stock[3]-before[3] > 1 {
				t.Fatal("yield", delta)
			}
		}
	}
	if e.ach.Mining.Stock[3] == 0 || r.level(e.ach.Mining) != 10 {
		t.Fatal("rare crystal or mining level cap")
	}
}

func TestMiningRefine(t *testing.T) {
	w := newWorld("lorencia", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	for i, v := range w.content.Mining.Recipes {
		e := &Entity{Kind: "player"}
		m := &e.ach.Mining
		m.Stock[i] = v.Need
		for j := range e.Inv {
			e.Inv[j] = Item{TplID: 101, Count: stackMax}
		}
		q := miningRequest{Action: "refine", ID: i + 1}
		w.mine(e, q, time.Now())
		if m.Stock[i] != v.Need {
			t.Fatal("lost stock on full bag")
		}
		e.Inv[0] = Item{}
		w.mine(e, q, time.Now())
		w.mine(e, q, time.Now())
		if m.Stock[i] != 0 || bagCount(e, v.Item) != 1 {
			t.Fatal("refine", v)
		}
	}
}
