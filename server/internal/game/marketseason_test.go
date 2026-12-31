package game

import (
	"context"
	"os"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestMarketSeasonSales(t *testing.T) {
	w, s, b, rival, _ := marketFixture(t)
	board := func() *marketBoard {
		t.Helper()
		out := w.market(s, marketRequest{Action: "season", Price: 999999})
		if !out.OK || out.Season == nil || out.Season.Month != raceMonth(time.Now()) {
			t.Fatal(out)
		}
		return out.Season
	}
	list := func(auction bool, scope string) int64 {
		t.Helper()
		q := offer(s)
		q.Scope = scope
		if auction {
			q.Auction, q.Buyout = true, 200
		}
		if out := w.market(s, q); !out.OK {
			t.Fatal(out)
		}
		return w.market(s, marketRequest{Action: "browse", Mine: true, Scope: scope}).Rows[0].ID
	}
	if !w.market(s, marketRequest{Action: "cancel", ID: list(false, "")}).OK || !w.market(b, marketRequest{Action: "buy", Scope: "stall", ID: list(false, "stall")}).OK || len(board().Top) != 0 {
		t.Fatal("cancellation and stall should not rank")
	}
	buy := marketRequest{Action: "buy", ID: list(false, "")}
	if w.market(s, buy).OK || !w.market(b, buy).OK || w.market(b, buy).OK || board().Me.Sales != 101 {
		t.Fatal("expected one pre-tax sale", board())
	}
	bid := marketRequest{Action: "bid", ID: list(true, ""), Price: 120}
	if !w.market(b, bid).OK || board().Me.Sales != 101 {
		t.Fatal("unsettled bid")
	}
	bid.Price = 200
	if !w.market(rival, bid).OK || board().Me.Sales != 301 {
		t.Fatal("buyout")
	}
	l := store.Listing{Price: 250, Increment: 5, Bidder: b.AccountID, Expires: time.Now().Unix() - 1, Item: offer(s).Item, Name: "短剑"}
	if err := w.realm.marketDB.ListMarket(context.Background(), l, 10, w.snapshotPlayer(s)); err != nil {
		t.Fatal(err)
	}
	w.expireMarket()
	w.expireMarket()
	if got := board(); got.Me.Sales != 551 || got.Me.Rank != 1 || len(got.Top) != 1 || got.Top[0] != got.Me {
		t.Fatal(got)
	}
	w.content.MarketSeason = nil
	if w.market(s, marketRequest{Action: "season"}).OK || w.marketSaleMonth() != "" {
		t.Fatal("disabled")
	}
}

func TestMarketSeasonRollover(t *testing.T) {
	b, _ := friendFixture(t, 4)
	c := loadTestContent(t)
	r := &Realm{marketDB: b.db, content: c, log: discardLog()}
	ctx := context.Background()
	for i, total := range []int{500, 500, 1000000000, 300} {
		p := store.PlayerData{AccountID: int64(i + 1), Name: "seller"}
		l := store.Listing{Price: total, Expires: 1, Item: store.MailAttachment{TplID: 2, Count: 1}}
		n := 1
		if i == 2 {
			n = 4
		}
		for j := 0; j < n; j++ {
			if err := b.db.ListMarket(ctx, l, 10, p); err != nil {
				t.Fatal(err)
			}
			ids, err := b.db.ExpiredMarket(ctx)
			if err != nil || len(ids) != 1 {
				t.Fatal(ids, err)
			}
			if _, err = b.db.Settle(ctx, ids[0], true, func(store.Listing) (store.Settlement, error) {
				return store.Settlement{Sold: true, SaleMonth: "2026-12"}, nil
			}); err != nil {
				t.Fatal(err)
			}
		}
	}
	next := time.Date(2026, 12, 31, 16, 0, 0, 0, time.UTC)
	r.settleMarketSeason(next.Add(-time.Second))
	if rows, err := b.db.RushBoard(store.MarketSeason, "2026-12", 4); err != nil || len(rows) != 4 || rows[3].Rank != 4 {
		t.Fatal(rows, err)
	}
	r.settleMarketSeason(next)
	r.settleMarketSeason(next)
	for i, gold := range []int{60000, 30000, 100000, 0} {
		m, err := b.db.ListMails(context.Background(), int64(i+1), 10)
		if err != nil || (gold == 0 && len(m) != 0) || (gold > 0 && (len(m) != 1 || m[0].Attachments[0].Gold != gold)) {
			t.Fatal(i, m, err)
		}
	}
}

func TestMarketSeasonConfig(t *testing.T) {
	var c Content
	path := filepath.Join(t.TempDir(), "marketseason.yaml")
	if err := c.loadMarketSeason(path); err != nil || len(c.MarketSeason) != 0 {
		t.Fatal(err)
	}
	for _, bad := range []string{"[1,1]", "[1,2,1]", "[5,4,0]", "[1000001,2,1]"} {
		if err := os.WriteFile(path, []byte("gold: "+bad), 0600); err != nil {
			t.Fatal(err)
		}
		if c.loadMarketSeason(path) == nil {
			t.Fatal(bad)
		}
	}
}
