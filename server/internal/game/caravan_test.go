package game

import (
	"context"
	"math"
	"mirserver/internal/store"
	"testing"
)

func TestCaravanPrices(t *testing.T) {
	c := loadTestContent(t).Caravan
	if len(c.Goods) != 3 || c.Capacity != 6 {
		t.Fatal(c)
	}
	g := c.Goods[0]
	buy, sell := g.quote("lorencia", "2026-12-30")
	again, _ := g.quote("lorencia", "2026-12-30")
	tomorrow, _ := g.quote("lorencia", "2026-12-31")
	_, remote := g.quote("devias", "2026-12-30")
	if buy != again || buy == tomorrow || sell >= buy || remote <= buy {
		t.Fatal(buy, again, tomorrow, sell, remote)
	}
}

func TestCaravanNextCost(t *testing.T) {
	w := &World{mapID: "lorencia", content: loadTestContent(t)}
	g := w.content.Caravan.Goods[0]
	e := &Entity{cargo: map[string]int{g.ID: 3}, cargoCosts: map[string][]int{g.ID: {350, 420}}}
	const day = "2026-12-30"
	_, sell := g.quote(w.mapID, day)
	q := caravanRequest{Action: "info"}
	for i, want := range []any{nil, 350, 420, nil} {
		s := w.caravan(e, q, day)
		if got := s["rows"].([]map[string]any)[0]["nextCost"]; got != want {
			t.Fatalf("after %d sales: cost %v, want %v", i, got, want)
		}
		q = caravanRequest{Action: "sell", Map: w.mapID, Day: day, ID: g.ID, Price: sell, Held: 3 - i}
	}
}

func TestCaravanBuySell(t *testing.T) {
	db := store.NewMemory()
	w := &World{mapID: "lorencia", content: loadTestContent(t), players: db}
	w.content.Caravan.Capacity = 1
	e := &Entity{Kind: "player", ID: 1, AccountID: 11, Gold: 1000, Level: 10, Class: 1}
	const day = "2026-12-30"
	g := w.content.Caravan.Goods[0]
	buy, local := g.quote(w.mapID, day)
	q := caravanRequest{Action: "buy", Map: w.mapID, Day: day, ID: g.ID, Price: buy}
	reject := func(bad caravanRequest) {
		t.Helper()
		gold, n := e.Gold, cargoUsed(e)
		w.caravan(e, bad, day)
		if e.Gold != gold || cargoUsed(e) != n {
			t.Fatalf("accepted %+v", bad)
		}
	}
	bad := q
	bad.Price--
	reject(bad)
	bad = q
	bad.Day = "yesterday"
	reject(bad)
	bad = q
	bad.Action = "sell"
	bad.Price = local
	reject(bad)
	e.Gold = buy - 1
	reject(q)
	e.Gold = 1000
	w.players = failingBagStore{db}
	reject(q)
	w.players = db
	s := w.caravan(e, q, day)
	if e.Gold != 1000-buy || s["used"] != 1 || e.cargo[g.ID] != 1 {
		t.Fatal(s)
	}
	reject(q)
	q.Held = 1
	reject(q)
	data, err := db.LoadPlayer(context.Background(), 11)
	if err != nil || data.Cargo[g.ID] != 1 || data.Gold != e.Gold {
		t.Fatal(data.Cargo, err)
	}
	w.mapID = "devias"
	e = &Entity{Kind: "player", ID: 1, AccountID: 11}
	w.applyPlayerData(e, data)
	q.Action = "sell"
	q.Price = local
	reject(q)
	q.Map = w.mapID
	_, q.Price = g.quote(q.Map, day)
	e.Gold = math.MaxInt
	reject(q)
	e.Gold = data.Gold
	w.instance = true
	reject(q)
	w.instance = false
	w.players = failingBagStore{db}
	reject(q)
	w.players = db
	s = w.caravan(e, q, day)
	if e.Gold != 1000-buy+q.Price || len(e.cargo) != 0 || s["used"] != 0 {
		t.Fatal(s)
	}
	reject(q)
}
