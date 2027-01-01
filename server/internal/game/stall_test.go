package game

import (
	"context"
	"mirserver/internal/store"
	"testing"
)

func TestStallBuyOffline(t *testing.T) {
	w, s, b, r, path := marketFixture(t)
	q := offer(s)
	q.Scope = "stall"
	w.content.Stall.Limit = 1
	q.Auction = true
	if w.market(s, q).OK {
		t.Fatal("auction in stall")
	}
	q.Auction = false
	if out := w.market(s, q); !out.OK || !slotEmpty(s.Inv[0]) || s.Gold != 10000 {
		t.Fatal(out)
	}
	offer(s)
	if w.market(s, q).OK || slotEmpty(s.Inv[0]) {
		t.Fatal("stall limit")
	}
	if !w.market(r, qForStall(r)).OK {
		t.Fatal("second stall")
	}
	w.realm.marketDB.Close()
	db, err := store.OpenSQLite(context.Background(), path)
	if err != nil {
		t.Fatal(err)
	}
	w.realm.marketDB = db
	w.realm.mails = db
	browse := marketRequest{Action: "browse"}
	if o := w.market(b, browse); !o.OK || len(o.Rows) != 0 {
		t.Fatal(o)
	}
	browse.Scope = "stall"
	if o := w.market(b, browse); !o.OK || len(o.Rows) != 2 {
		t.Fatal(o)
	}
	browse.StallID = s.AccountID
	o := w.market(b, browse)
	if !o.OK || len(o.Rows) != 1 || o.Rows[0].StallID != s.AccountID {
		t.Fatal(o)
	}
	buy := marketRequest{Action: "buy", ID: o.Rows[0].ID}
	if w.market(b, buy).OK {
		t.Fatal("wrong venue")
	}
	buy.Scope = "stall"
	if w.market(s, buy).OK {
		t.Fatal("self purchase")
	}
	if out := w.market(b, buy); !out.OK || b.Gold != 9899 || b.Inv[0].Level != 9 || !b.Inv[0].Luck {
		t.Fatal(out)
	}
	if w.market(r, buy).OK || singleMail(t, w, s).Attachments[0].Gold != 96 {
		t.Fatal("settlement")
	}
	log := marketRequest{Scope: "stall", Action: "stallSales", StallID: s.AccountID}
	if o := w.market(b, log); !o.OK || len(o.Sales) != 0 {
		t.Fatal("private receipts", o)
	}
	w.content.Stall.Tax = 10
	o = w.market(s, log)
	if !o.OK || len(o.Sales) != 1 || o.Sales[0].Price != 101 || o.Sales[0].Tax != 5 || o.Sales[0].Level != 9 || o.Sales[0].Sold <= 0 {
		t.Fatal(o)
	}
	log.Scope = ""
	if w.market(s, log).OK {
		t.Fatal("wrong venue receipts")
	}
}

func qForStall(e *Entity) marketRequest {
	q := offer(e)
	q.Scope = "stall"
	return q
}
