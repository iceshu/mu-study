package game

import (
	"context"
	"reflect"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestSweepPersonalRecordFeeYieldAndCap(t *testing.T) {
	w := &World{content: loadTestContent(t), rnd: alwaysLow}
	now := time.Date(2026, 3, 1, 15, 59, 59, 0, time.UTC)
	for _, tc := range []struct {
		kind      string
		gold, exp int
	}{{kindBloodCastle, 1800, 1800}, {kindDevilSquare, 180, 360}, {"party", 2100, 720}} {
		t.Run(tc.kind, func(t *testing.T) {
			e := &Entity{Kind: "player", Level: 80, Gold: 100}
			q := sweepRequest{Kind: tc.kind, Fee: 100}
			if got := w.runSweep(e, q, now); got != "尚未通关" {
				t.Fatal(got)
			}
			e.ach.CastleWon = true
			e.ach.SquareBest = 10
			e.ach.Clears = 1
			q.Fee = 0
			if got := w.runSweep(e, q, now); got != "费用已更新，请确认" {
				t.Fatal(got)
			}
			q.Fee = 100
			e.Gold = 99
			if got := w.runSweep(e, q, now); got != "金币不足" {
				t.Fatal(got)
			}
			e.Gold = 100
			for i := 1; i <= 2; i++ {
				msg := w.runSweep(e, q, now)
				if e.Gold != 100+i*(tc.gold-100) || e.Exp != tc.exp*i {
					t.Fatal(msg, e.Gold, e.Exp)
				}
			}
			if got := w.runSweep(e, q, now); got != "今日次数已用完" {
				t.Fatal(got)
			}
			w.runSweep(e, q, now.Add(time.Second))
			if e.Exp != 3*tc.exp {
				t.Fatal("midnight reset")
			}
		})
	}
	e := &Entity{Kind: "player", Level: 80}
	e.tower.Best = 3
	w.runSweep(e, sweepRequest{Kind: "tower"}, time.Now())
	if !e.tower.Swept || e.Gold != 90 || e.Exp != 45 {
		t.Fatal(e.tower, e.Gold, e.Exp)
	}
	w.runSweep(e, sweepRequest{Kind: "tower"}, time.Now())
	if e.Gold != 90 {
		t.Fatal("duplicate tower reward")
	}
}

func TestSweepClaimReadyAtomic(t *testing.T) {
	now := time.Now()
	w := &World{content: loadTestContent(t), rnd: alwaysLow, players: failingBagStore{store.NewMemory()}}
	e := &Entity{AccountID: 1, Kind: "player", Level: 40, Gold: 500}
	e.pendingOffline = store.OfflineEarnings{Minutes: 10, Gold: 400, Exp: 80}
	e.resetDaily(now)
	e.daily.Counts[0] = 20
	e.pass = store.PassProgress{Season: passSeason(now), XP: 70, Elite: true}
	e.ach.SevenStart = now.Unix()
	e.ach.Kills = 20
	e.ach.Enhance = 1
	e.ach.CastleWon = true
	before := *e
	if ok, msg := w.claimReady(e, now); ok || msg != "保存失败，请重试" || !reflect.DeepEqual(*e, before) {
		t.Fatal("partial claim", msg)
	}
	if msg := w.runSweep(e, sweepRequest{Kind: kindBloodCastle, Fee: 100}, now); msg != "保存失败，请重试" || !reflect.DeepEqual(*e, before) {
		t.Fatal("partial sweep", msg)
	}
	db := store.NewMemory()
	w.players = db
	for i := range e.Inv {
		e.Inv[i] = Item{TplID: 3, Count: 1}
	}
	full := *e
	if ok, _ := w.claimReady(e, now); ok || !reflect.DeepEqual(*e, full) {
		t.Fatal("full bag partial claim")
	}
	*e = before
	if ok, msg := w.claimReady(e, now); !ok {
		t.Fatal(msg)
	}
	if e.pendingOffline.Minutes != 0 || e.Exp != 200 || e.daily.LastSign != dailyDate(now) || !e.daily.Chests[0] || !e.daily.Claimed[0] || e.pass.FreeClaims != 1 || e.pass.EliteClaims != 1 || e.ach.SevenClaims != 15|sevenBit(29) {
		t.Fatal(e.daily, e.pass, e.ach, e.Exp)
	}
	data, err := db.LoadPlayer(context.Background(), 1)
	if err != nil || data.Gold != e.Gold || data.Pending.Minutes != 0 || data.Achievements != e.ach || data.Pass != e.pass || data.Daily != e.daily {
		t.Fatal("snapshot", err)
	}
	after := *e
	if ok, _ := w.claimReady(e, now); ok || !reflect.DeepEqual(*e, after) {
		t.Fatal("duplicate claim")
	}
}
