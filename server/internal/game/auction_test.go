package game

import (
	"context"
	"database/sql"
	"strings"
	"testing"
	"time"
)

func TestAuctionEscrow(t *testing.T) {
	w, s, b, r, path := marketFixture(t)
	ctx := context.Background()
	db, err := sql.Open("sqlite", path)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	deadline := func(seconds int64) int64 {
		at := time.Now().Unix() + seconds
		if _, err := db.Exec(`UPDATE market SET expires=?`, at); err != nil {
			t.Fatal(err)
		}
		return at
	}
	q := offer(s)
	q.Auction = true
	q.Hours = 12
	if !w.market(s, q).OK || len(w.market(b, marketRequest{Action: "browse"}).Rows) != 0 {
		t.Fatal("auction scope")
	}
	browse := marketRequest{Action: "browse", Scope: "auction"}
	l := w.market(b, browse).Rows[0]
	bid := marketRequest{Action: "bid", ID: l.ID, Price: 101}
	if w.market(s, bid).OK || w.market(b, marketRequest{Action: "buy", ID: l.ID}).OK {
		t.Fatal("auction bypass")
	}
	watch := marketRequest{Action: "watch", ID: l.ID, Watching: true}
	if !w.market(r, watch).OK || !w.market(r, marketRequest{Action: "browse", Scope: "watch"}).Rows[0].Watching {
		t.Fatal("watch")
	}
	at := deadline(90)
	w.realm.market.ExtensionCap = 1
	if !w.market(b, bid).OK || b.Gold != 9899 || w.market(s, marketRequest{Action: "cancel", ID: l.ID}).OK {
		t.Fatal("escrow")
	}
	saved, err := w.realm.marketDB.LoadPlayer(ctx, b.AccountID)
	if err != nil || saved.Gold != 9899 {
		t.Fatal(err, saved)
	}
	mine := marketRequest{Action: "browse", Scope: "bids"}
	l = w.market(b, mine).Rows[0]
	if l.Expires != at+300 || !l.Leading || l.Minimum != 107 || l.MyBid != 101 {
		t.Fatal(l)
	}
	at = deadline(75)
	bid.Price = 106
	if w.market(r, bid).OK {
		t.Fatal("rounded increment")
	}
	bid.Price = 110
	r.Gold = 1
	if w.market(r, bid).OK {
		t.Fatal("funds")
	}
	r.Gold = 10000
	if !w.market(r, bid).OK || r.Gold != 9890 || w.market(b, mine).Rows[0].Leading || w.market(r, browse).Rows[0].Expires != at {
		t.Fatal("outbid or extension cap")
	}
	if m := singleMail(t, w, b); m.Attachments[0].Gold != 101 || m.Title != outbidTitle || !strings.Contains(m.Body, "短剑 被超越 · 101 金") {
		t.Fatal("refund")
	}
	w.expireMarket()
	w.expireMarket()
	m, err := w.mailStore().ListMails(ctx, r.AccountID, 10)
	if err != nil || len(m) != 1 || m[0].Title != "拍卖 · 即将结束" {
		t.Fatal(err, m)
	}
	deadline(-1)
	bid.Price = 200
	if w.market(b, bid).OK {
		t.Fatal("late bid")
	}
	w.expireMarket()
	w.expireMarket()
	m, err = w.mailStore().ListMails(ctx, r.AccountID, 10)
	if err != nil || len(m) != 2 || !m[0].Attachments[0].Luck || singleMail(t, w, s).Attachments[0].Gold != 105 {
		t.Fatal(err, m)
	}
	if len(w.market(r, mine).Rows) != 0 {
		t.Fatal("stale interest")
	}
}

func TestAuctionBuyout(t *testing.T) {
	for _, self := range []bool{true, false} {
		w, s, b, r, _ := marketFixture(t)
		q := offer(s)
		q.Auction = true
		q.Buyout = 100
		if w.market(s, q).OK {
			t.Fatal("low buyout")
		}
		q.Buyout = 200
		if !w.market(s, q).OK {
			t.Fatal("list")
		}
		id := w.market(s, marketRequest{Action: "browse", Mine: true}).Rows[0].ID
		bid := marketRequest{Action: "bid", ID: id, Price: 120}
		if !w.market(b, bid).OK {
			t.Fatal("bid")
		}
		if self {
			r = b
		}
		bid.Price = 200
		bid.MaxDebit = 80
		if !self {
			if w.market(r, bid).OK || r.Gold != 10000 {
				t.Fatal("stale buyout preview must not debit full price")
			}
			bid.MaxDebit = 0 // older clients
		}
		if !w.market(r, bid).OK || w.market(r, bid).OK || r.Gold != 9800 || singleMail(t, w, s).Attachments[0].Gold != 190 || singleMail(t, w, r).Attachments[0].Level != 9 {
			t.Fatal("buyout")
		}
		if !self && singleMail(t, w, b).Attachments[0].Gold != 120 {
			t.Fatal("missing refund")
		}
	}
}

func TestAuctionConcurrentBid(t *testing.T) {
	w, s, b, r, _ := marketFixture(t)
	q := offer(s)
	q.Auction = true
	if !w.market(s, q).OK {
		t.Fatal("list")
	}
	browse := marketRequest{Action: "browse", Scope: "auction"}
	bid := marketRequest{Action: "bid", ID: w.market(s, browse).Rows[0].ID, Price: q.Price}
	results := make(chan bool, 2)
	for _, player := range []*Entity{b, r} {
		go func(e *Entity) {
			other := &World{realm: w.realm, content: w.content, log: w.log}
			results <- other.market(e, bid).OK
		}(player)
	}
	if <-results == <-results || b.Gold+r.Gold != 20000-q.Price {
		t.Fatal("same-price bids must escrow exactly once")
	}
}

func TestAuctionEndingOrder(t *testing.T) {
	w, seller, buyer, rival, _ := marketFixture(t)
	for i := range 12 {
		s := seller
		if i >= 6 {
			s = rival
		}
		q := offer(s)
		q.Auction = true
		if i == 0 {
			q.Hours = 12
		}
		if !w.market(s, q).OK {
			t.Fatal("list", i)
		}
	}
	q := marketRequest{Action: "browse", Scope: "auction", Sort: "ending"}
	first := w.market(buyer, q)
	if !first.More || len(first.Rows) != 10 || first.Rows[0].Expires >= first.Rows[1].Expires {
		t.Fatal("earliest auction should precede newer listings across pages")
	}
	q.Page = 1
	if rows := w.market(buyer, q).Rows; len(rows) != 2 || rows[0].Expires < first.Rows[9].Expires {
		t.Fatal(rows)
	}
}

func TestAuctionNoBid(t *testing.T) {
	w, s, watcher, _, path := marketFixture(t)
	q := offer(s)
	q.Auction = true
	if !w.market(s, q).OK {
		t.Fatal("list")
	}
	db, err := sql.Open("sqlite", path)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	id := w.market(s, marketRequest{Action: "browse", Scope: "auction"}).Rows[0].ID
	if !w.market(watcher, marketRequest{Action: "watch", ID: id, Watching: true}).OK {
		t.Fatal("watch")
	}
	if _, err = db.Exec(`UPDATE market SET expires=unixepoch()+90`); err != nil {
		t.Fatal(err)
	}
	w.expireMarket()
	m, err := w.mailStore().ListMails(context.Background(), watcher.AccountID, 10)
	if err != nil || len(m) != 1 || m[0].Title != "拍卖 · 即将结束" {
		t.Fatal(m, err)
	}
	if _, err = db.Exec(`UPDATE market SET expires=0`); err != nil {
		t.Fatal(err)
	}
	w.expireMarket()
	w.expireMarket()
	if !singleMail(t, w, s).Attachments[0].Luck {
		t.Fatal("return")
	}
}
