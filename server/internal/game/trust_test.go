package game

import (
	"reflect"
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestTrustLoginCheckpoint(t *testing.T) {
	w := &World{content: loadTestContent(t), players: store.NewMemory(), rnd: alwaysLow}
	now := time.Date(2026, 12, 20, 6, 0, 0, 0, time.UTC)
	e := &Entity{AccountID: 1, Kind: "player", Level: 80, Gold: 300}
	e.tower.Best = 3
	q := proto.TrustRequest{Action: "save", Mask: 7, Fee: 100}
	if msg := w.saveTrust(e, q); e.ach.Trust.Mask != 7 || e.Gold != 300 {
		t.Fatal(msg)
	}
	e.lastSeen = now.Add(-30 * time.Minute).Unix()
	if err := w.bankOffline(e, now); err != nil {
		t.Fatal(err)
	}
	if e.Gold != 1590 || e.Exp != 315 || e.ach.Trust.Paid != 300 || !e.tower.Swept || e.arenaUsage.Used != 1 || !e.daily.Claimed[0] || e.daily.Points != 30 || e.pass.XP != 40 || e.pendingOffline.Minutes != 30 {
		t.Fatalf("login: gold=%d exp=%d report=%+v daily=%+v pass=%+v", e.Gold, e.Exp, e.ach.Trust, e.daily, e.pass)
	}
	again := &Entity{AccountID: 1, Kind: "player"}
	if ok, err := w.loadPlayerInto(again); !ok || err != nil {
		t.Fatal(err)
	}
	if again.ach.Trust != e.ach.Trust {
		t.Fatal("report not saved")
	}
	w.saveTrust(again, proto.TrustRequest{})
	w.saveTrust(again, q)
	if err := w.bankOffline(again, now.Add(time.Hour)); err != nil {
		t.Fatal(err)
	}
	if again.Gold != e.Gold || again.Exp != e.Exp || again.arenaUsage.Used != 1 || again.ach.Trust != e.ach.Trust {
		t.Fatal("duplicate settlement")
	}
	if err := w.bankOffline(again, now.Add(24*time.Hour)); err != nil {
		t.Fatal(err)
	}
	if again.Gold != 2880 || again.ach.Trust.Day == e.ach.Trust.Day || again.arenaUsage.Used != 1 {
		t.Fatal("new day", again.Gold, again.ach.Trust)
	}
}

func TestTrustFeeGuardsAndRollback(t *testing.T) {
	w := &World{content: loadTestContent(t), players: store.NewMemory()}
	now := time.Now()
	e := &Entity{AccountID: 1, Level: 80, Gold: 100, Kind: "player", lastSeen: now.Add(-time.Hour).Unix()}
	for _, q := range []proto.TrustRequest{{Mask: 2, Fee: 1}, {Mask: 8, Fee: 100}} {
		w.saveTrust(e, q)
		if e.ach.Trust.Mask != 0 {
			t.Fatal("invalid quote or mask applied")
		}
	}
	w.players = failingBagStore{store.NewMemory()}
	w.saveTrust(e, proto.TrustRequest{Mask: 2, Fee: 100})
	if e.ach.Trust.Mask != 0 {
		t.Fatal("failed plan save applied")
	}
	e.ach.Trust = store.Trust{Mask: 2, Fee: 100}
	before := *e
	if w.bankOffline(e, now) == nil || !reflect.DeepEqual(*e, before) {
		t.Fatal("failed checkpoint leaked changes")
	}
	for _, tc := range []struct {
		name                     string
		gold, fee, minutes, used int
	}{{"short", 100, 100, 29, 0}, {"poor", 99, 100, 60, 0}, {"changed", 100, 101, 60, 0}, {"spent", 100, 100, 60, 5}} {
		t.Run(tc.name, func(t *testing.T) {
			next := before
			next.Gold = tc.gold
			next.ach.Trust.Fee = tc.fee
			next.lastSeen = now.Unix() - int64(tc.minutes*60)
			next.arenaUsage = store.TowerProgress{Day: dailyDate(now), Used: tc.used}
			w.stageTrust(&next, now)
			if next.Gold != tc.gold || next.Exp != 0 || next.ach.Trust.Paid != 0 || next.arenaUsage.Used != tc.used || (next.ach.Trust.Day == "") != (tc.minutes < 30) {
				t.Fatal(next.ach.Trust)
			}
		})
	}
	e.ach.Trust.Mask = 6
	e.Gold = 200
	w.stageTrust(e, now)
	if e.Gold != 100 || e.ach.Trust.Paid != 100 || e.ach.Trust.Results[2] == "" || e.tower.Swept {
		t.Fatal("locked tower charged", e.ach.Trust)
	}
}
