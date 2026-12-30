package game

import (
	"encoding/json"
	"os"
	"testing"
	"time"
)

func TestBlackMarketStockAndDiscount(t *testing.T) {
	w := codexWorld(t)
	now := time.Date(2026, 5, 3, 15, 59, 59, 0, time.UTC)
	e := &Entity{Kind: "player", Class: 1, Level: 1, Gold: 500000}
	state := w.blackMarket(e, blackRequest{Action: "info"}, now)
	offers := state["offers"].([3]blackOffer)
	seen := map[int]bool{}
	for _, o := range offers {
		base := w.content.Items[o.ID].Price
		if seen[o.ID] || o.Base != base || o.Price*10 != base*o.Tenths || o.Price <= base/2 || o.Price >= base || o.Stock != 3 {
			t.Fatal(o)
		}
		seen[o.ID] = true
	}
	o := offers[0]
	q := blackRequest{"buy", 20260503, o.ID, o.Price, 0}
	bad := q
	bad.Price--
	w.blackMarket(e, bad, now)
	if e.Gold != 500000 || e.Inv[0].Count != 0 {
		t.Fatal("accepted forged quote")
	}
	w.blackMarket(e, q, now)
	saved := w.snapshotPlayer(e)
	e = &Entity{Kind: "player"}
	w.applyPlayerData(e, saved)
	w.blackMarket(e, q, now)
	if e.Inv[0].Count != 1 || e.Gold != 500000-o.Price {
		t.Fatal("replayed purchase")
	}
	for q.Bought = 1; q.Bought <= o.Stock; q.Bought++ {
		state = w.blackMarket(e, q, now)
	}
	if e.Inv[0].TplID != o.ID || e.Inv[0].Count != o.Stock || e.Gold != 500000-o.Stock*o.Price || state["offers"].([3]blackOffer)[0].Bought != o.Stock {
		t.Fatal(state)
	}
	if path := os.Getenv("BLACKMARKET_FIXTURE"); path != "" {
		state["msg"] = ""
		data, err := json.Marshal(state)
		if err != nil {
			t.Fatal(err)
		}
		if err = os.WriteFile(path, data, 0644); err != nil {
			t.Fatal(err)
		}
	}
	tomorrow := now.Add(time.Second)
	next := w.blackMarket(e, blackRequest{Action: "info"}, tomorrow)["offers"].([3]blackOffer)
	if next == offers || e.blackMarket.Day != 20260504 || e.blackMarket.Bought != [3]int{} {
		t.Fatal(next)
	}
	stale := blackRequest{"buy", q.Day, next[0].ID, next[0].Price, 0}
	w.blackMarket(e, stale, tomorrow)
	if e.Gold != 500000-o.Stock*o.Price {
		t.Fatal("stale day")
	}
}
