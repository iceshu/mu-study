package game

import (
	"context"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestFestivalCalendar(t *testing.T) {
	w := sevenWorld(t)
	e := &Entity{Kind: "player"}
	at := time.Date(2026, 12, 31, 15, 59, 59, 0, time.UTC)
	state := func() *proto.FestivalState { return w.dailyState(e, at).Festival }
	if v := state(); v.Day != 1 || v.Days != 1 || v.Claimed {
		t.Fatal(v)
	}
	// No claim on the first day. An idle player crosses the year boundary.
	w.entities[1] = e
	at = at.Add(time.Second)
	w.tickDaily(at)
	if e.ach.Festival.Days != 2 || state().Days != 2 {
		t.Fatal(e.ach.Festival)
	}
	q := proto.DailyClaim{Date: dailyDate(at), Kind: "login", ID: 1}
	if w.claimDaily(e, q, at).OK {
		t.Fatal("missed gift")
	}
	q.ID = 2
	if !w.claimDaily(e, q, at).OK || w.claimDaily(e, q, at).OK || !state().Claimed || e.Gold != 800 || state().Balance != 3 {
		t.Fatal(state(), e.Gold)
	}
	for i := 3; i <= 8; i++ {
		at = at.AddDate(0, 0, 1)
		if v := state(); v.Day != (i-1)%7+1 || v.Days != i || v.Claimed {
			t.Fatal(v)
		}
	}
	at = at.AddDate(0, 0, 2)
	if v := state(); v.Days != 1 || v.Day != 1 || v.Balance != 3 || w.claimDaily(e, q, at).OK {
		t.Fatal(v)
	}
}

func TestFestivalExchange(t *testing.T) {
	w := sevenWorld(t)
	e := &Entity{Kind: "player", AccountID: 1}
	at := time.Date(2026, 12, 24, 16, 0, 0, 0, time.UTC)
	bought := 0
	q := proto.DailyClaim{Kind: "festival", Date: dailyDate(at), ID: 1, Bought: &bought}
	buy := func() bool { return w.claimDaily(e, q, at).OK }
	if w.dailyState(e, at.Add(-time.Second)).Festival.Open || !w.dailyState(e, at).Festival.Open || buy() {
		t.Fatal("window or insufficient funds")
	}
	e.ach.Festival.Lanterns = 30
	q.ID = 4
	if buy() {
		t.Fatal("unknown item")
	}
	q.ID = 1
	q.Bought = nil
	if buy() {
		t.Fatal("missing count")
	}
	q.Bought = &bought
	for i := range e.Inv {
		e.Inv[i] = Item{TplID: 1, Count: 1}
	}
	if buy() {
		t.Fatal("bag full")
	}
	for i := range e.Inv {
		e.Inv[i] = Item{}
	}
	w.players = failingBagStore{store.NewMemory()}
	if buy() || e.ach.Festival.Lanterns != 30 || bagCount(e, tplBless) != 0 {
		t.Fatal("save failure leaked")
	}
	w.players = nil
	for ; bought < 6; bought++ {
		if !buy() || buy() {
			t.Fatal("purchase or replay", bought)
		}
	}
	if buy() || e.ach.Festival.Lanterns != 12 || bagCount(e, tplBless) != 6 {
		t.Fatal("stock or cost")
	}
	at = time.Date(2027, 2, 22, 0, 0, 0, 0, shanghai)
	q.ID, q.Date, bought = 2, dailyDate(at), 0
	if buy() || w.dailyState(e, at).Festival.Open {
		t.Fatal("end exclusive")
	}
	if !w.claimDaily(e, proto.DailyClaim{Kind: "login", Date: q.Date, ID: 1}, at).OK || e.ach.Festival.Lanterns != 12 {
		t.Fatal("off season gold only")
	}
}

func TestFestivalLoginReconnect(t *testing.T) {
	w := sevenWorld(t)
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, filepath.Join(t.TempDir(), "festival.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	a, err := db.Create(ctx, "festival", "fixture", 1)
	if err != nil {
		t.Fatal(err)
	}
	w.players = db
	at := time.Date(2027, 1, 4, 0, 0, 0, 0, shanghai)
	e := &Entity{AccountID: a.ID, Kind: "player", Class: 1, Level: 10}
	if w.comebackEligible(e, at) {
		t.Fatal("new player")
	}
	e.lastSeen = at.Add(-72 * time.Hour).Unix()
	if w.comebackEligible(e, at.Add(-time.Second)) {
		t.Fatal("early")
	}
	if err = w.bankOffline(e, at); err != nil {
		t.Fatal(err)
	}
	reload := func() {
		e = &Entity{AccountID: a.ID, Kind: "player", Class: 1}
		if ok, err := w.loadPlayerInto(e); !ok || err != nil {
			t.Fatal(err)
		}
	}
	reload()
	if e.ach.Festival.Days != 1 || w.boostRemaining(e, at) != 7*86400 {
		t.Fatal("login not saved")
	}
	q := proto.DailyClaim{Kind: "login", Date: dailyDate(at), ID: 1}
	zero := 0
	buy := proto.DailyClaim{Kind: "festival", Date: q.Date, ID: 1, Bought: &zero}
	if !w.claimDaily(e, q, at).OK || !w.claimDaily(e, buy, at).OK {
		t.Fatal("claims failed")
	}
	reload()
	at = at.Add(time.Hour)
	if err = w.bankOffline(e, at); err != nil {
		t.Fatal(err)
	}
	v := w.dailyState(e, at).Festival
	if !v.Claimed || v.Days != 1 || v.Balance != 0 || v.Offers[0].Bought != 1 || e.Gold != 500 || bagCount(e, tplBless) != 1 || w.claimDaily(e, q, at).OK || w.claimDaily(e, buy, at).OK {
		t.Fatal(v, e.Gold)
	}
	if v.ExpPct != w.content.Comeback.ExpPct || v.BoostSeconds != 167*3600 || w.comebackEligible(e, at.Add(4*24*time.Hour)) {
		t.Fatal("boost renewed", v)
	}
	end := at.Add(167 * time.Hour)
	if w.boostRemaining(e, end.Add(-time.Second)) != 1 || w.dailyState(e, end).Festival.BoostSeconds != 0 {
		t.Fatal("expiry")
	}
}
