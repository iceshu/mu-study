package game

import (
	"context"
	"database/sql"
	"testing"

	"mirserver/internal/store"
)

func TestExchangeCross(t *testing.T) {
	w, s, b, r, path := marketFixture(t)
	w.mapID = "lorencia"
	lot := store.MailAttachment{TplID: 201, Count: 2}
	order := marketRequest{Action: "order", Price: 1000, Item: lot, Hours: 24}
	ask := marketRequest{Action: "list", Price: 900, Item: lot, Hours: 24}
	post := func(e *Entity, q marketRequest) {
		t.Helper()
		if out := w.market(e, q); !out.OK {
			t.Fatal(out)
		}
	}
	post(b, order)
	order.Price = 1100
	post(r, order)
	post(b, order)
	w.mapID = "devias"
	s.Inv[0] = Item{TplID: 201, Count: 2}
	post(s, ask)
	if s.Gold != 9991 || bagCount(s, 201) != 0 || singleMail(t, w, s).Attachments[0].Gold != 1034 || singleMail(t, w, r).Attachments[0].Count != 2 {
		t.Fatal("highest, FIFO, freight")
	}
	orders := marketRequest{Action: "browse", Scope: "orders"}
	if rows := w.market(b, orders).Rows; len(rows) != 2 || !rows[0].Mine || !rows[1].Mine {
		t.Fatal(rows)
	}
	// Own bids and mismatched lots cannot cross.
	b.Inv[0] = Item{TplID: 201, Count: 2}
	post(b, ask)
	order.Item.Count = 3
	post(r, order)
	browse := marketRequest{Action: "browse"}
	id := w.market(s, browse).Rows[0].ID
	order.Item = lot
	post(s, order)
	if w.market(s, marketRequest{Action: "buy", ID: id}).OK {
		t.Fatal("stale ask reused")
	}
	mail, err := w.mailStore().ListMails(context.Background(), s.AccountID, 10)
	if err != nil || len(mail) != 2 || len(mail[0].Attachments) != 2 || mail[0].Attachments[1].Gold != 200 || mail[0].Attachments[0].Count != 2 {
		t.Fatal(mail, err)
	}
	hours := w.priceWatch(s, priceRequest{Action: "info", ID: 201})["hourly"].([]store.Hour)
	if len(hours) != 1 || hours[0].Trades != 2 || hours[0].Open != 550 || hours[0].Close != 450 || hours[0].Volume != 4 || hours[0].Turnover != 2000 {
		t.Fatal(hours)
	}
	if burned := w.market(s, browse).Config.Burned; burned != 111 {
		t.Fatal(burned)
	}
	// Fail after escrow deletion and history writes: neither side is published.
	db, err := sql.Open("sqlite", path)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	if _, err = db.Exec(`CREATE TRIGGER fail_exchange BEFORE INSERT ON mails BEGIN SELECT RAISE(ABORT,'rollback'); END`); err != nil {
		t.Fatal(err)
	}
	s.Inv[0] = Item{TplID: 201, Count: 2}
	before := s.Gold
	if w.market(s, ask).OK || bagCount(s, 201) != 2 || before != s.Gold || len(w.market(s, orders).Rows) != 3 || w.market(s, browse).Config.Burned != 111 {
		t.Fatal("failed trade leaked")
	}
}

func TestExchangeFestival(t *testing.T) {
	w, s, b, _, path := marketFixture(t)
	b.Gold = 1000000
	q := offer(s)
	q.Price = 1000000
	if !w.market(s, q).OK || s.Gold != 0 {
		t.Fatal("fee")
	}
	id := marketID(t, w, s)
	if !w.market(b, marketRequest{Action: "buy", ID: id}).OK {
		t.Fatal("purchase")
	}
	browse := marketRequest{Action: "browse"}
	if c := w.market(s, browse).Config; c.Burned != store.FestivalGoal || c.Fee != 0 {
		t.Fatal(c)
	}
	q = offer(s)
	q.FreeOnly = true
	if !w.market(s, q).OK || s.Gold != 0 {
		t.Fatal("free listing")
	}
	db, err := sql.Open("sqlite", path)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	if _, err = db.Exec(`UPDATE market_sink SET day=day-1`); err != nil {
		t.Fatal(err)
	}
	s.Gold = 100
	s.Inv[0] = Item{TplID: 2, Count: 1, Level: 9, Luck: true, Exc: []string{"atkPct"}}
	if w.market(s, q).OK || s.Gold != 100 || w.market(s, browse).Config.Fee != 1 {
		t.Fatal("expired quote")
	}
}
