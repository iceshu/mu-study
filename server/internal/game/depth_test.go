package game

import (
	"context"
	"database/sql"
	"mirserver/internal/store"
	"testing"
)

func TestDepthOrders(t *testing.T) {
	w, s, b, _, path := marketFixture(t)
	w.mapID = "lorencia"
	q := marketRequest{Action: "order", Hours: 24, Price: 1000, Item: store.MailAttachment{TplID: 201, Count: 4, Gold: 500, Level: 10}}
	if !w.market(b, q).OK || b.Gold != 9000 {
		t.Fatal("escrow")
	}
	if len(w.market(s, marketRequest{Action: "browse"}).Rows) != 0 || w.priceWatch(s, priceRequest{Action: "info", ID: 201})["floor"] != 0 {
		t.Fatal("order leaked into offers")
	}
	browse := marketRequest{Action: "browse", Scope: "orders"}
	w.mapID = "devias"
	l := w.market(s, browse).Rows[0]
	if l.Rate != 6 || !l.Order || l.Item.Gold != 0 || l.Item.Level != 0 {
		t.Fatal(l)
	}
	fill := marketRequest{Action: "fill", ID: l.ID, Rate: 6}
	if w.market(b, fill).OK || w.market(s, fill).OK || w.market(s, marketRequest{Action: "buy", ID: l.ID}).OK || w.market(b, marketRequest{Action: "relist", Price: 1, Hours: 24, ID: l.ID}).OK {
		t.Fatal("invalid fill or escrow conversion")
	}
	s.Inv[0] = Item{TplID: 201, Count: 2}
	s.Inv[1] = Item{TplID: 201, Count: 3}
	if !w.market(s, fill).OK || w.market(s, fill).OK || bagCount(s, 201) != 1 || singleMail(t, w, s).Attachments[0].Gold != 940 || singleMail(t, w, b).Attachments[0].Count != 4 {
		t.Fatal("settlement")
	}
	if !w.market(b, q).OK {
		t.Fatal("second order")
	}
	cancel := marketRequest{Action: "cancel", ID: w.market(b, browse).Rows[0].ID}
	if w.market(s, cancel).OK || !w.market(b, cancel).OK || w.market(b, cancel).OK {
		t.Fatal("cancel")
	}
	if !w.market(b, q).OK {
		t.Fatal("third order")
	}
	db, err := sql.Open("sqlite", path)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	if _, err = db.Exec(`UPDATE market SET expires=0`); err != nil {
		t.Fatal(err)
	}
	w.expireMarket()
	w.expireMarket()
	mails, _ := w.mailStore().ListMails(context.Background(), b.AccountID, 10)
	if len(mails) != 3 || mails[0].Attachments[0].Gold != 1000 || mails[1].Attachments[0].Gold != 1000 {
		t.Fatal(mails)
	}
}

func TestDepthRestock(t *testing.T) {
	w, s, b, _, _ := marketFixture(t)
	w.mapID = "lorencia"
	s.Inv[0] = Item{TplID: 201, Count: 6}
	q := marketRequest{Action: "list", Scope: "stall", Price: 200, Hours: 24, Batches: 4, Item: store.MailAttachment{TplID: 201, Count: 6}}
	if w.market(s, q).OK || bagCount(s, 201) != 6 {
		t.Fatal("uneven split")
	}
	q.Batches = 3
	if out := w.market(s, q); !out.OK || bagCount(s, 201) != 0 {
		t.Fatal(out)
	}
	browse := marketRequest{Scope: "stall", Action: "browse"}
	l := w.market(b, browse).Rows[0]
	buy := marketRequest{Action: "buy", Scope: "stall", ID: l.ID}
	w.mapID = "devias"
	if !w.market(b, buy).OK || w.market(b, buy).OK || bagCount(b, 201) != 2 || singleMail(t, w, s).Attachments[0].Gold != 188 {
		t.Fatal("batch payout")
	}
	next := w.market(s, browse).Rows[0]
	if next.Reserve != 1 || next.ID == l.ID || next.Expires != l.Expires || next.Origin != l.Origin {
		t.Fatal(next)
	}
	if !w.market(s, marketRequest{Action: "relist", Scope: "stall", Price: 150, Hours: 24, ID: next.ID}).OK {
		t.Fatal("relist")
	}
	buy.ID = w.market(b, browse).Rows[0].ID
	if !w.market(b, buy).OK {
		t.Fatal("second batch")
	}
	if !w.market(s, marketRequest{Action: "cancel", Scope: "stall", ID: w.market(s, browse).Rows[0].ID}).OK || bagCount(s, 201) != 2 {
		t.Fatal("return")
	}
	daily := w.priceWatch(s, priceRequest{Action: "info", ID: 201})["daily"].([]store.Candle)
	if len(daily) != 1 || daily[0].Open != 100 || daily[0].High != 100 || daily[0].Low != 75 || daily[0].Close != 75 || daily[0].Volume != 4 {
		t.Fatal(daily)
	}
}

func TestDepthRates(t *testing.T) {
	for total, rate := range map[int]int{9999: 6, 10000: 7, 99999: 7, 100000: 8} {
		if tradeRate(5, "a", "b", total) != rate || tradeRate(5, "a", "a", total) != 5 || tradeRate(5, "", "b", total) != 5 {
			t.Fatal(total)
		}
	}
}
