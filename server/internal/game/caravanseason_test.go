package game

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestCaravanSeason(t *testing.T) {
	b, reopen := friendFixture(t, 4)
	c := loadTestContent(t)
	w := &World{players: b.db, content: c}
	g := c.Caravan.Goods[0]
	const dec = "2026-12-30"
	const jan = "2027-01-01"
	buy, local := g.quote("lorencia", dec)
	_, remote := g.quote("devias", dec)
	trade := func(e *Entity, market, day, action string) {
		t.Helper()
		w.mapID = market
		price, sell := g.quote(market, day)
		if action == "sell" {
			price = sell
		}
		q := caravanRequest{Action: action, Map: market, Day: day, ID: g.ID, Held: e.cargo[g.ID], Price: price}
		before := e.Gold
		s := w.caravan(e, q, day)
		if before == e.Gold {
			t.Fatal(s)
		}
		after := e.Gold
		w.caravan(e, q, day)
		if e.Gold != after {
			t.Fatal("replayed trade")
		}
	}
	var e *Entity
	for i, n := range []int{1, 2, 1, 0} {
		e = &Entity{Kind: "player", AccountID: int64(i + 1), Name: fmt.Sprintf("user%d", i+1), Gold: 50000, Class: 1, Level: 1}
		for j := 0; j < n; j++ {
			trade(e, "lorencia", dec, "buy")
			trade(e, "devias", dec, "sell")
		}
	}
	// Pre-upgrade cargo is sold first and earns no season credit.
	e.cargo = map[string]int{g.ID: 1}
	trade(e, "lorencia", dec, "buy")
	trade(e, "devias", dec, "sell")
	trade(e, "devias", dec, "buy")
	b = reopen()
	w.players = b.db
	data, err := b.db.LoadPlayer(context.Background(), 4)
	if err != nil {
		t.Fatal(err)
	}
	w.applyPlayerData(e, data)
	trade(e, "lorencia", dec, "sell")
	board := w.caravanSeasonBoard(4, "2026-12")
	top := board["top"].([]caravanPlace)
	me := board["me"].(caravanPlace)
	if len(top) != 3 || top[0].Name != "user2" || top[0].Profit != int64(2*(remote-buy)) || top[1].Name != "user1" || me.Rank != 0 || me.Profit != int64(local-buy) {
		t.Fatal(board)
	}
	trade(e, "devias", jan, "sell")
	cost, _ := g.quote("devias", dec)
	_, price := g.quote("devias", jan)
	trade(e, "lorencia", jan, "buy")
	trade(e, "devias", jan, "sell")
	x, _ := g.quote("lorencia", jan)
	want := int64(price - cost + price - x)
	if want <= 0 || w.caravanSeasonBoard(4, "2027-01")["me"].(caravanPlace).Profit != want {
		t.Fatal("cross-month basis or loss offset", want)
	}
	r := &Realm{players: b.db, content: c, log: discardLog()}
	next := time.Date(2027, 1, 1, 0, 0, 0, 0, shanghai).UTC()
	r.settleCaravanSeason(next)
	trade(e, "lorencia", dec, "buy")
	trade(e, "devias", dec, "sell")
	r.settleCaravanSeason(next)
	r.settleCaravanSeason(next.AddDate(0, 1, 1))
	for i, gold := range []int{60000, 100000, 30000, 100000} {
		mails, err := b.db.ListMails(context.Background(), int64(i+1), 10)
		if err != nil || len(mails) != 1 || len(mails[0].Attachments) != 1 || mails[0].Attachments[0].Gold != gold {
			t.Fatal(i, mails, err)
		}
	}
}

func TestCaravanSeasonLossDoesNotWinEmptyPodium(t *testing.T) {
	b, _ := friendFixture(t, 1)
	c := loadTestContent(t)
	w := &World{players: b.db, content: c, mapID: "lorencia"}
	e := &Entity{Kind: "player", AccountID: 1, Name: "user1", Gold: 50000, Class: 1, Level: 1}
	const day = "2026-12-30"
	g := c.Caravan.Goods[0]
	buy, sell := g.quote(w.mapID, day)
	q := caravanRequest{Action: "buy", Map: w.mapID, Day: day, ID: g.ID, Price: buy}
	w.caravan(e, q, day)
	q.Action, q.Price, q.Held = "sell", sell, 1
	board := w.caravan(e, q, day)["season"].(map[string]any)
	if len(board["top"].([]caravanPlace)) != 0 || board["me"].(caravanPlace).Profit >= 0 {
		t.Fatal(board)
	}
	r := &Realm{players: b.db, content: c, log: discardLog()}
	r.settleCaravanSeason(time.Date(2027, 1, 1, 0, 0, 0, 0, shanghai))
	if mails, err := b.db.ListMails(context.Background(), 1, 10); err != nil || len(mails) != 0 {
		t.Fatal(mails, err)
	}
}

func TestCaravanSeasonConfig(t *testing.T) {
	c := loadTestContent(t)
	path := filepath.Join(t.TempDir(), "caravanseason.yaml")
	for _, bad := range []string{"[1,1]", "[1,2,1]", "[5,4,0]", "[1000001,2,1]"} {
		if err := os.WriteFile(path, []byte("gold: "+bad), 0600); err != nil {
			t.Fatal(err)
		}
		if c.loadCaravanSeason(path) == nil {
			t.Fatal(bad)
		}
	}
}
