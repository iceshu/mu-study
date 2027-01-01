package game

import (
	"context"
	"sync/atomic"
	"testing"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestDailyHooksAndClaims(t *testing.T) {
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	w.rnd = alwaysLow
	e := &Entity{ID: 1, Kind: "player", Level: 20, HP: 100}
	w.entities[1] = e
	now := time.Now()
	date := dailyDate(now)
	claim := func(kind string, id int) bool {
		return w.claimDaily(e, proto.DailyClaim{Date: date, Kind: kind, ID: id}, now).OK
	}
	if claim("task", 1) || claim("chest", 30) || claim("other", 1) {
		t.Fatal("unearned reward")
	}
	for i := 0; i < 21; i++ {
		w.killMonster(&Entity{ID: int64(100 + i), Kind: "monster", TplID: -1}, e, now)
	}
	if e.daily.Counts[0] != 20 || !claim("task", 1) || claim("task", 1) || e.daily.Points != 30 || e.Exp != 120 || e.Gold != 1500 {
		t.Fatal(e.daily, e.Exp, e.Gold)
	}
	if !claim("chest", 30) || claim("chest", 30) || bagCount(e, tplBless) != 1 || bagCount(e, tplTreasure) != 1 || e.Gold != 4500 {
		t.Fatal(e.daily, e.Inv[0])
	}
	if w.tryRecycle(e, "white").OK || e.daily.Counts[3] != 0 {
		t.Fatal("empty recycle")
	}
	e.Inv[2] = Item{TplID: 3, Count: 1}
	if !w.tryRecycle(e, "white").OK || !claim("task", 4) {
		t.Fatal(e.daily)
	}
	s := eventScript{def: EventDef{Kind: kindDevilSquare}, score: map[int64]int{1: 1}}
	s.finish(w, now)
	if !claim("task", 2) || !claim("chest", 60) || claim("chest", 100) {
		t.Fatal(e.daily)
	}
	sess := &net.Session{}
	bindPlayer(w, e, sess)
	e.Inv[8] = Item{TplID: 3, Count: 1}
	e.Inv[9] = Item{TplID: tplBless, Count: 1}
	w.handleEnhance(sess, 1, 8, 9)
	if !claim("task", 3) || !claim("chest", 100) || claim("chest", 100) {
		t.Fatal(e.daily)
	}
}

func TestDailyClaimAll(t *testing.T) {
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	w.rnd = alwaysLow
	e := &Entity{ID: 1, Kind: "player", Level: 20, HP: 100}
	now := time.Now()
	req := proto.DailyClaim{Kind: "all", Date: dailyDate(now)}
	w.dailyState(e, now)
	e.daily.Counts[0], e.daily.Counts[1] = 20, 1
	for i := range e.Inv {
		e.Inv[i] = Item{TplID: 3, Count: 1}
	}
	e.Inv[0] = Item{} // treasure fits; chest does not
	if w.claimDaily(e, req, now).OK || e.daily.Points != 0 || e.Gold != 0 || e.Exp != 0 || bagCount(e, tplTreasure) != 0 {
		t.Fatal("partial settlement")
	}
	e.Inv[1], e.Inv[2] = Item{}, Item{}
	if !w.claimDaily(e, req, now).OK || e.daily.Points != 60 || e.Gold != 13000 || bagCount(e, tplBless) != 2 || w.dailyState(e, now).Signed {
		t.Fatal(e.daily, e.Gold)
	}
	if w.claimDaily(e, req, now).OK || e.Gold != 13000 {
		t.Fatal("replayed daily rewards")
	}
}

func TestDailyShanghaiCycle(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	e := &Entity{Kind: "player"}
	now := time.Date(2026, 1, 1, 15, 59, 59, 0, time.UTC)
	sign := func(day int) {
		t.Helper()
		req := proto.DailyClaim{Date: dailyDate(now), Kind: "signin", ID: day}
		if !w.claimDaily(e, req, now).OK || w.claimDaily(e, req, now).OK {
			t.Fatal(day, e.daily)
		}
	}
	sign(1)
	e.daily.Points = 100
	e.daily.Counts[0] = 20
	e.daily.Claimed[0] = true
	e.daily.Chests = [3]bool{true, true, true}
	if got := w.dailyState(e, now).ResetIn; got != 1 {
		t.Fatalf("seconds to midnight: %d", got)
	}
	if w.dailyState(e, now).Claimable {
		t.Fatal("unexpected dot after claims")
	}
	now = now.Add(time.Second)
	w.entities = map[int64]*Entity{1: e}
	w.tickDaily(now)
	if e.daily.Date != "2026-01-02" {
		t.Fatal("idle player not reset")
	}
	s := w.dailyState(e, now)
	if s.ResetIn != 86400 || s.Date != "2026-01-02" || s.Day != 2 || s.Signed || s.Points != 0 || s.Tasks[0].Count != 0 || s.Tasks[0].Claimed || s.Chests[0].Claimed {
		t.Fatal(s)
	}
	if w.claimDaily(e, proto.DailyClaim{Date: "2026-01-01", Kind: "signin", ID: 2}, now).OK {
		t.Fatal("stale request")
	}
	for i := 2; i <= 7; i++ {
		sign(i)
		now = now.Add(24 * time.Hour)
	}
	sign(1)
	now = now.Add(48 * time.Hour)
	sign(1)
}

func TestDailySQLite(t *testing.T) {
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, t.TempDir()+"/daily.db")
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	a, err := db.Create(ctx, "hero", "test", 1)
	if err != nil {
		t.Fatal(err)
	}
	w := &World{content: loadTestContent(t), players: db}
	e := &Entity{Kind: "player", AccountID: a.ID, Level: 1}
	now := time.Now()
	req := proto.DailyClaim{Date: dailyDate(now), Kind: "signin", ID: 1}
	w.dailyAction(e, "guild")
	if !w.claimDaily(e, req, now).OK {
		t.Fatal("claim")
	}
	loaded := &Entity{AccountID: a.ID}
	if ok, err := w.loadPlayerInto(loaded); err != nil || !ok || loaded.daily != e.daily || loaded.Gold != 1000 || w.claimDaily(loaded, req, now).OK {
		t.Fatal(err, loaded.daily)
	}
	db.Close()
	req.Kind = "task"
	req.ID = 5
	if w.claimDaily(loaded, req, now).OK || loaded.daily != e.daily || loaded.Exp != 0 || loaded.Gold != 1000 {
		t.Fatal("failed save leaked reward")
	}
}
