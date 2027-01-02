package game

import (
	"context"
	"mirserver/internal/proto"
	"mirserver/internal/store"
	"testing"
	"time"
)

func TestTrioDraft(t *testing.T) {
	d := trioDraft{Captain: trioUnit{"captain", 1, 9000}, Block: 2}
	for i := range d.Allies {
		d.Allies[i] = trioUnit{"ally", i%3 + 1, 9000}
		d.Enemies[i] = trioUnit{"enemy", i%3 + 1, 500}
	}
	d.Enemies[0].Power = 900000
	q := proto.ArenaRequest{Ban: 1, Focus: 2, Picks: []int{1, 2}}
	b := d.fight(q)
	if b == nil || !b.Win || len(b.Frames) < 2 || b.Units[3] != d.Enemies[1] {
		t.Fatal(b)
	}
	q.Ban = 4
	if d.fight(q).Win {
		t.Fatal("boss not banned")
	}
	q.Focus = 4
	if d.fight(q) != nil {
		t.Fatal("focus banned")
	}
	q.Focus = 3
	for _, bad := range [][]int{nil, {1}, {1, 3}, {2, 2}, {0, 1}, {1, 5}, {1, 2, 4}} {
		q.Picks = bad
		if d.fight(q) != nil {
			t.Fatal(bad)
		}
	}
}

func TestTrioLedger(t *testing.T) {
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, t.TempDir()+"/trio.db")
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	a, err := db.Create(ctx, "Captain", "hash", 1)
	if err != nil {
		t.Fatal(err)
	}
	if err := db.ArenaSnapshot(store.PlayerData{AccountID: a.ID, Name: "Captain"}, "2027-01-01"); err != nil {
		t.Fatal(err)
	}
	w := &World{content: loadTestContent(t)}
	e := &Entity{AccountID: a.ID, Class: 1, Level: 50}
	now := time.Date(2027, 1, 30, 15, 59, 59, 0, time.UTC)
	get := func() trioState { return w.trioAction(db, e, proto.ArenaRequest{Action: "trio"}, now) }
	var q proto.ArenaRequest
	for i := 0; i < trioDaily; i++ {
		s := get()
		if s.Offer == nil || s.Used != i || *s.Offer != *get().Offer {
			t.Fatal(s)
		}
		q = proto.ArenaRequest{Action: "trioFight", Month: s.Month, Revision: s.Revision, Ban: 1, Focus: 2}
		for n := 1; len(q.Picks) < 2; n++ {
			if n != s.Offer.Block+1 {
				q.Picks = append(q.Picks, n)
			}
		}
		e.Dead = true
		if x := w.trioAction(db, e, q, now); x.Battle != nil || x.Used != i {
			t.Fatal(x)
		}
		e.Dead = false
		if x := w.trioAction(db, e, q, now); x.Battle == nil || x.Used != i+1 {
			t.Fatal(x)
		}
		if x := w.trioAction(db, e, q, now); x.Battle != nil || x.Used != i+1 {
			t.Fatal(x)
		}
	}
	if get().Offer != nil {
		t.Fatal("quota")
	}
	now = now.Add(time.Second)
	s := get()
	if s.Used != 0 || s.Offer == nil {
		t.Fatal(s)
	}
	p, err := db.Trio(s.Month, e.AccountID)
	if err != nil {
		t.Fatal(err)
	}
	p.Points, p.Peak = 59, 60
	if err := db.SaveTrio(s.Month, e.AccountID, p); err != nil {
		t.Fatal(err)
	}
	if db.SaveTrio(s.Month, e.AccountID, p) == nil {
		t.Fatal("stale write")
	}
	now = now.AddDate(0, 0, 1)
	if x := get(); x.Peak != 0 || x.Points != 0 || x.Month != "2027-02" {
		t.Fatal(x)
	}
	for range 2 {
		if _, err := db.SettleTrio(ladderSeason(now), trioReward); err != nil {
			t.Fatal(err)
		}
	}
	mails, err := db.ListMails(ctx, a.ID, 10)
	if err != nil || len(mails) != 1 || mails[0].Attachments[0].Gold != 15000 {
		t.Fatal(mails, err)
	}
	for points, want := range map[int]int{9: 0, 10: 5000, 179: 15000, 180: 35000, 400: 80000} {
		if _, gold := trioReward(points); gold != want {
			t.Fatal(points, gold)
		}
	}
}
