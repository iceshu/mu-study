package game

import (
	"context"
	"mirserver/internal/store"
	"path/filepath"
	"testing"
	"time"
)

func TestWallOrders(t *testing.T) {
	a := guildWar{cfg: siegeCfg(t)}
	a.reset(time.Now())
	a.running = true
	a.bids = []store.SiegeBid{{ID: 1}, {ID: 2}}
	a.publish()
	now := a.start.Add(time.Second)
	p := &Entity{AccountID: 1, warGuild: 1, X: 24, Y: 40}
	q := &Entity{AccountID: 2, warGuild: 2, X: 24, Y: 40}
	f := &a.flags[0]
	f.Owner = 1
	a.build(p, "merc", now)
	if f.MercTime != 0 {
		t.Fatal("free hire")
	}
	a.earn(p, 20)
	a.build(p, "merc", now)
	a.build(p, "merc", now)
	if a.report(p, now).Credit != 10 || a.merit[1] != 20 {
		t.Fatal("double charge or lost MVP")
	}
	for range 10 {
		a.step([]*Entity{q})
	}
	if f.HP != 80 || f.MercTime != 0 {
		t.Fatal(f)
	}
	a.earn(q, 10)
	a.build(q, "merc", now)
	for range 5 {
		a.step(nil)
	}
	if f.HP != 40 {
		t.Fatal(f)
	}
	a.build(p, "repair", now)
	for range 3 {
		a.step([]*Entity{p})
	}
	if f.HP != 31 || f.Repair != 3 {
		t.Fatal(f)
	}
	a.step([]*Entity{p, q})
	if f.Repair != 0 {
		t.Fatal("contest")
	}
	a.step(nil)
	a.build(p, "repair", now)
	p.X = 33
	a.step([]*Entity{p})
	if f.Repair != 0 {
		t.Fatal("left worksite")
	}
	p.X = 24
	a.build(p, "repair", now)
	for range 6 {
		a.step([]*Entity{p})
	}
	if f.HP != 65 || a.rally(1) != 0 {
		t.Fatal(f)
	}
	a.reset(a.end)
	if a.spent[1] != 0 || a.hired(1) {
		t.Fatal("round leak")
	}
}

func TestCastleTax(t *testing.T) {
	ctx := context.Background()
	path := filepath.Join(t.TempDir(), "tax.db")
	db, err := store.OpenSQLite(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	var lords []store.CastleLord
	for i, name := range []string{"first", "second"} {
		if _, err = db.Create(ctx, name, "test", 1); err != nil {
			t.Fatal(err)
		}
		g, err := db.CreateGuild(ctx, store.GuildCreate{Name: name, LeaderName: name, LeaderAccountID: int64(i + 1)})
		if err != nil {
			t.Fatal(err)
		}
		lords = append(lords, store.CastleLord{ID: g.ID, Name: name, Day: []string{"2026-01-04", "2026-01-11"}[i]})
	}
	l := lords[0]
	if err = db.Crown(l, 100); err != nil {
		t.Fatal(err)
	}
	if db.SetCastleTax(l, 2, 10) == nil || db.SetCastleTax(l, 1, 11) == nil {
		t.Fatal("invalid tax")
	}
	if err = db.SetCastleTax(l, 1, 10); err != nil {
		t.Fatal(err)
	}
	db.Close()
	db, err = store.OpenSQLite(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	l, err = db.LastLord()
	if err != nil || l.Rate != 10 {
		t.Fatal(l, err)
	}
	a := guildWar{cfg: siegeCfg(t), lord: l}
	a.publish()
	if a.view.Load().Gold != a.cfg.Gold-5 {
		t.Fatal("no tradeoff")
	}
	for range 2 {
		if err = db.CrownSiege(lords[1], 1001, 0, 0); err != nil {
			t.Fatal(err)
		}
	}
	if db.SetCastleTax(l, 1, 5) == nil {
		t.Fatal("expired reign")
	}
	last, err := db.LastLord()
	if err != nil || last.Rate != 0 {
		t.Fatal(last, err)
	}
	for id, want := range map[int64]int{1: 200, 2: 901} {
		mails, err := db.ListMails(ctx, id, 10)
		if err != nil {
			t.Fatal(err)
		}
		sum := 0
		for _, m := range mails {
			sum += m.Attachments[0].Gold
		}
		if sum != want {
			t.Fatal(id, sum)
		}
	}
}
