package game

import (
	"context"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/store"
)

func marketFixture(t *testing.T) (*World, *Entity, *Entity, *Entity, string) {
	t.Helper()
	path := filepath.Join(t.TempDir(), "market.db")
	db, err := store.OpenSQLite(context.Background(), path)
	if err != nil {
		t.Fatal(err)
	}
	cfg, err := LoadMarketConfig(filepath.Join(moduleRoot(t), "configs", "market.yaml"))
	if err != nil {
		t.Fatal(err)
	}
	r := &Realm{market: cfg, marketDB: db, mails: db}
	t.Cleanup(func() { r.marketDB.Close() })
	w := &World{realm: r, content: loadTestContent(t), log: discardLog()}
	player := func(name string) *Entity {
		acc, err := db.Create(context.Background(), name, "hash", 1)
		if err != nil {
			t.Fatal(err)
		}
		return &Entity{ID: acc.ID, AccountID: acc.ID, Name: name, Gold: 10000, Class: 1, Level: 10}
	}
	return w, player("seller"), player("buyer"), player("rival"), path
}

func offer(e *Entity) marketRequest {
	e.Inv[0] = Item{TplID: 2, Count: 1, Level: 9, Luck: true, Exc: []string{"atkPct"}}
	return marketRequest{Action: "list", Hours: 24, Price: 101, Item: store.MailAttachment{TplID: 2, Count: 1, Level: 9, Luck: true, Exc: []string{"atkPct"}}}
}

func marketID(t *testing.T, w *World, e *Entity) int64 {
	t.Helper()
	b := w.market(e, marketRequest{Action: "browse", Category: "武器", Sort: "level", Search: "短剑"})
	if !b.OK || len(b.Rows) != 1 || !b.Rows[0].Mine || b.Rows[0].Item.Level != 9 {
		t.Fatalf("browse %+v", b)
	}
	return b.Rows[0].ID
}

func singleMail(t *testing.T, w *World, e *Entity) store.Mail {
	t.Helper()
	m, err := w.mailStore().ListMails(context.Background(), e.AccountID, 10)
	if err != nil || len(m) != 1 || len(m[0].Attachments) != 1 {
		t.Fatalf("mail %+v %v", m, err)
	}
	return m[0]
}

func TestMarketRelist(t *testing.T) {
	w, s, b, _, _ := marketFixture(t)
	w.realm.market.Limit = 1
	if out := w.market(s, offer(s)); !out.OK {
		t.Fatal(out)
	}
	id := marketID(t, w, s)
	q := marketRequest{Action: "relist", ID: id, Price: 301, Hours: 24, Item: store.MailAttachment{TplID: 999}}
	if w.market(b, q).OK || b.Gold != 10000 {
		t.Fatal("non-owner relist")
	}
	q.Scope = "stall"
	if w.market(s, q).OK {
		t.Fatal("venue switch")
	}
	q.Scope = ""
	if out := w.market(s, q); !out.OK || s.Gold != 9994 || !slotEmpty(s.Inv[0]) {
		t.Fatal(out, s.Gold)
	}
	if w.market(s, q).OK || s.Gold != 9994 || w.market(b, marketRequest{Action: "buy", ID: id}).OK {
		t.Fatal("stale ID reused")
	}
	info := priceRequest{Action: "info", ID: 2}
	if w.priceWatch(b, info)["floor"] != 301 || w.priceWatch(s, info)["floor"] != 0 {
		t.Fatal("wrong competing price")
	}
	if !w.market(b, marketRequest{Action: "buy", ID: marketID(t, w, s)}).OK || b.Gold != 9699 || b.Inv[0].TplID != 2 || !b.Inv[0].Luck {
		t.Fatal("escrow changed")
	}
}

func TestMarketDoubleBuyRestart(t *testing.T) {
	w, s, b, r, path := marketFixture(t)
	ctx := context.Background()
	if out := w.market(s, offer(s)); !out.OK || s.Gold != 9998 || !slotEmpty(s.Inv[0]) {
		t.Fatal(out)
	}
	w.realm.marketDB.Close()
	db, err := store.OpenSQLite(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	w.realm.marketDB = db
	w.realm.mails = db
	saved, err := db.LoadPlayer(ctx, s.AccountID)
	if err != nil || saved.Gold != 9998 || len(saved.Inventory) != 0 {
		t.Fatal(saved, err)
	}
	buy := marketRequest{Action: "buy", ID: marketID(t, w, s)}
	if w.market(s, buy).OK || w.market(b, marketRequest{Action: "cancel", ID: buy.ID}).OK {
		t.Fatal("ownership")
	}
	b.Gold = 1
	if w.market(b, buy).OK || b.Gold != 1 {
		t.Fatal("insufficient")
	}
	b.Gold = 10000
	ch := make(chan bool, 2)
	for _, e := range []*Entity{b, r} {
		go func() { other := &World{realm: w.realm, content: w.content, log: w.log}; ch <- other.market(e, buy).OK }()
	}
	if <-ch == <-ch || b.Gold+r.Gold != 19899 || b.Inv[0].Level+r.Inv[0].Level != 9 {
		t.Fatal("double sale")
	}
	winner := b
	if r.Gold < 10000 {
		winner = r
	}
	saved, err = db.LoadPlayer(ctx, winner.AccountID)
	if err != nil || saved.Gold != 9899 || len(saved.Inventory) != 1 || !saved.Inventory[0].Luck {
		t.Fatal(saved, err)
	}
	m := singleMail(t, w, s)
	if m.Attachments[0].Gold != 96 {
		t.Fatal(m)
	}
	if ok, msg := w.tryClaimMail(s, m.ID); !ok || s.Gold != 10094 {
		t.Fatal(msg, s.Gold)
	}
	if ok, _ := w.tryClaimMail(s, m.ID); ok || s.Gold != 10094 {
		t.Fatal("duplicate claim")
	}
	saved, err = db.LoadPlayer(ctx, s.AccountID)
	if err != nil || saved.Gold != 10094 {
		t.Fatal(saved, err)
	}
}

func TestMarketCancelExpiryAndFullBag(t *testing.T) {
	w, s, b, _, _ := marketFixture(t)
	q := offer(s)
	q.Hours = 48
	for _, act := range []string{"cancel", "buy"} {
		if !w.market(s, q).OK {
			t.Fatal("list")
		}
		id := marketID(t, w, s)
		actor := s
		if act == "buy" {
			actor = b
			fillBag(b, 1)
		}
		req := marketRequest{Action: act, ID: id}
		if !w.market(actor, req).OK || w.market(actor, req).OK {
			t.Fatal(act)
		}
		if act == "cancel" && (!s.Inv[0].Luck || s.Inv[0].Level != 9) {
			t.Fatal("cancel item")
		}
	}
	m := singleMail(t, w, b)
	if ok, _ := w.tryClaimMail(b, m.ID); ok {
		t.Fatal("full")
	}
	b.Inv[0] = Item{}
	if ok, _ := w.tryClaimMail(b, m.ID); !ok || !b.Inv[0].Luck || b.Inv[0].Exc[0] != "atkPct" {
		t.Fatal("claim")
	}
	if !w.market(s, offer(s)).OK {
		t.Fatal("relist")
	}
	fillBag(s, 1)
	if !w.market(s, marketRequest{Action: "cancel", ID: marketID(t, w, s)}).OK {
		t.Fatal("cancel")
	}
	mails, _ := w.mailStore().ListMails(context.Background(), s.AccountID, 10)
	if len(mails) != 2 || !mails[0].Attachments[0].Luck {
		t.Fatal(mails)
	}
	l := store.Listing{Price: 100, Item: q.Item, Expires: time.Now().Unix() - 1}
	if err := w.realm.marketDB.ListMarket(context.Background(), l, 10, w.snapshotPlayer(b)); err != nil {
		t.Fatal(err)
	}
	w.expireMarket()
	w.expireMarket()
	mails, _ = w.mailStore().ListMails(context.Background(), b.AccountID, 10)
	if len(mails) != 2 || !mails[0].Attachments[0].Luck || mails[0].IsClaimed {
		t.Fatal(mails)
	}
}

func TestMarketBrowse(t *testing.T) {
	w, s, b, _, _ := marketFixture(t)
	for i := 1; i <= 11; i++ {
		owner := s
		if i == 11 {
			owner = b
		}
		q := offer(owner)
		q.Price = i
		q.Item.Level = i
		owner.Inv[0].Level = i
		if !w.market(owner, q).OK {
			t.Fatal(i)
		}
	}
	q := marketRequest{Action: "browse", Sort: "price"}
	first := w.market(b, q)
	if !first.More || len(first.Rows) != 10 || first.Rows[0].Price != 1 {
		t.Fatal(first)
	}
	q.Page = 1
	last := w.market(b, q)
	if last.More || len(last.Rows) != 1 || !last.Rows[0].Mine {
		t.Fatal(last)
	}
	q.Page, q.Sort = 0, "level"
	if got := w.market(b, q); len(got.Rows) != 10 || got.Rows[0].Item.Level != 11 {
		t.Fatal(got)
	}
	q.Mine = true
	if got := w.market(b, q); len(got.Rows) != 1 || !got.Rows[0].Mine {
		t.Fatal(got)
	}
	q.Category = "防具"
	if got := w.market(b, q); !got.OK || len(got.Rows) != 0 {
		t.Fatal(got)
	}
}

func TestMarketLimitRollback(t *testing.T) {
	w, s, _, _, _ := marketFixture(t)
	q := offer(s)
	q.Hours = 2
	if w.market(s, q).OK {
		t.Fatal("hours")
	}
	q.Hours = 24
	q.Item.Level = 8
	if w.market(s, q).OK {
		t.Fatal("stale")
	}
	for i := 0; i < 10; i++ {
		if !w.market(s, offer(s)).OK {
			t.Fatal(i)
		}
	}
	if w.market(s, offer(s)).OK || s.Gold != 9980 || s.Inv[0].Level != 9 {
		t.Fatal("limit rollback")
	}
}
