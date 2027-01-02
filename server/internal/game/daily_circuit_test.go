package game

import (
	"context"
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestDailyCircuitRotation(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	e := &Entity{Kind: "player"}
	monday := time.Date(2027, 1, 4, 0, 0, 0, 0, shanghai)
	for i, kind := range []string{kindBloodCastle, kindDevilSquare, "party", kindBloodCastle, kindDevilSquare, "party", kindDevilSquare} {
		now := monday.AddDate(0, 0, i)
		q := proto.DailyClaim{Kind: "featured", ID: 1, Date: dailyDate(now)}
		w.circuitClear(e, "other", now)
		if w.claimDaily(e, q, now).OK {
			t.Fatal("wrong dungeon", i)
		}
		w.circuitClear(e, kind, now)
		if !w.claimDaily(e, q, now).OK {
			t.Fatal("missing first clear", i)
		}
		w.circuitClear(e, kind, now)
		if w.claimDaily(e, q, now).OK {
			t.Fatal("repeat", i)
		}
		if w.dailyState(e, now).Circuit.Tomorrow != w.dailyState(e, now.AddDate(0, 0, 1)).Circuit.Dungeon {
			t.Fatal("preview", i)
		}
	}
	if bagCount(e, tplBless) != 8 {
		t.Fatal("expected Sunday double")
	}
}

func TestDailyCircuitWeekly(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	e := &Entity{Kind: "player"}
	now := time.Date(2027, 1, 2, 15, 59, 59, 0, time.UTC)
	claim := func(id int) bool {
		return w.claimDaily(e, proto.DailyClaim{Kind: "rush", ID: id, Date: dailyDate(now)}, now).OK
	}
	w.instance = true
	w.circuitKill(e, 13, now)
	w.instance = false
	w.circuitKill(e, 18, now)
	if claim(1) || claim(2) || claim(-1) || claim(4) {
		t.Fatal("unearned")
	}
	w.circuitKill(e, 13, now)
	w.circuitKill(e, 13, now)
	if !claim(1) || claim(1) || claim(2) {
		t.Fatal("replay")
	}
	now = now.Add(time.Second)
	w.circuitKill(e, 18, now)
	w.circuitKill(e, 23, now)
	if !claim(3) || !claim(2) || claim(1) || e.Gold != 21000 {
		t.Fatal(e.daily, e.Gold)
	}
	now = now.Add(24 * time.Hour)
	state := w.dailyState(e, now)
	if state.Circuit.Week != "2027-01-04" || claim(1) || e.daily.RushKills != 0 || e.daily.RushClaims != 0 {
		t.Fatal("Monday reset")
	}
}

func TestDailyCircuitCollect(t *testing.T) {
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, t.TempDir()+"/circuit.db")
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	a, err := db.Create(ctx, "hero", "test", 1)
	if err != nil {
		t.Fatal(err)
	}
	w := &World{content: loadTestContent(t), players: db, rnd: alwaysLow}
	e := &Entity{Kind: "player", AccountID: a.ID, Level: 20}
	now := time.Date(2027, 1, 11, 10, 0, 0, 0, shanghai)
	claim := func(kind string, id int) bool {
		return w.claimDaily(e, proto.DailyClaim{Kind: kind, ID: id, Date: dailyDate(now)}, now).OK
	}
	if !claim("signin", 1) {
		t.Fatal("sign")
	}
	now = now.AddDate(0, 0, 2)
	w.circuitClear(e, "party", now)
	w.circuitKill(e, 13, now)
	e.ach.MonthSignin.Days = 6
	if claim("recover", 7) || w.dailyState(e, now).Circuit.Recover != 2 {
		t.Fatal("invalid recovery")
	}
	for i := range e.Inv {
		e.Inv[i] = Item{TplID: 3, Count: 1}
	}
	before := e.daily
	if claim("collect", 0) || e.daily != before || e.ach.MonthSignin.Days != 6 || e.Gold != 1000 {
		t.Fatal("partial collect")
	}
	for i := range e.Inv {
		e.Inv[i] = Item{}
	}
	e.daily.Counts[0] = 20
	if !claim("collect", 0) || !e.daily.Chests[0] || bagCount(e, tplBless) != 2 || e.daily.Streak != 2 || !e.daily.FreezeUsed || !e.ach.MonthSignin.Claimed[0] || e.ach.MonthSignin.Days != 7 || e.Gold != 1000+1500+3000+1500+3000+w.content.MonthSignin.Milestones[0].Gold {
		t.Fatal(e.daily, e.Gold, e.ach.MonthSignin)
	}
	loaded := &Entity{AccountID: a.ID, Kind: "player"}
	if ok, err := w.loadPlayerInto(loaded); !ok || err != nil || loaded.daily != e.daily {
		t.Fatal(err, loaded.daily)
	}
	e = loaded
	if claim("collect", 0) || claim("recover", 2) {
		t.Fatal("replay")
	}
	now = now.AddDate(0, 0, 2)
	if claim("recover", 3) || w.dailyState(e, now).Circuit.Recover != 0 {
		t.Fatal("second recovery")
	}
	if !claim("signin", 1) {
		t.Fatal("restart")
	}
	now = now.AddDate(0, 0, 3)
	if claim("recover", 2) || w.dailyState(e, now).Circuit.FreezeUsed {
		t.Fatal("multiple missed days")
	}
}
