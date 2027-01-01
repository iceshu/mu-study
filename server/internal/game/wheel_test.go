package game

import (
	"context"
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestWheelWeightsAndPity(t *testing.T) {
	r := loadTestContent(t).Wheel
	counts := make([]int, len(r.Prizes))
	for n := 0; n < r.total; n++ {
		counts[r.pick(n, r.Pity-2)]++
		if !r.Prizes[r.pick(n, r.Pity-1)].Jackpot {
			t.Fatal("missed pity", n)
		}
	}
	for i, p := range r.Prizes {
		if counts[i] != p.Weight {
			t.Fatal(i, counts[i], p.Weight)
		}
	}
}

func TestWheelDailyLimitAndPersistence(t *testing.T) {
	db := store.NewMemory()
	w := &World{content: loadTestContent(t), players: failingBagStore{db}}
	r := w.content.Wheel
	e := &Entity{Kind: "player", AccountID: 1, Level: 80}
	now := time.Date(2026, 1, 1, 15, 59, 59, 0, time.UTC)
	e.ach.WheelMisses = r.Pity - 1
	spin := func(used, fee int) int {
		i, _ := w.spinWheel(e, now, proto.WheelRequest{Used: used, Fee: fee})
		return i
	}
	if spin(0, 0) != -1 || e.ach.WheelMisses != r.Pity-1 || e.ach.WheelSpins != 0 || e.Gold != 0 || e.ach.WheelHistory[0].Spin != 0 {
		t.Fatal("failed save leaked")
	}
	w.players = db
	if i := spin(0, 0); i < 0 || !r.Prizes[i].Jackpot || e.Gold != r.Prizes[i].Gold || e.ach.WheelMisses != 0 {
		t.Fatal("free pity spin", i)
	}
	if spin(0, 0) != -1 || spin(1, 0) != -1 {
		t.Fatal("free replay")
	}
	e.Gold = r.Fee - 1
	if spin(1, r.Fee) != -1 {
		t.Fatal("insufficient gold")
	}
	e.Gold = r.Fee * r.Limit
	for n := 1; n < r.Limit; n++ {
		before := e.Gold
		i := spin(n, r.Fee)
		if i < 0 || e.Gold != before-r.Fee+r.Prizes[i].Gold {
			t.Fatal("paid spin", n, i)
		}
		if spin(n, r.Fee) != -1 {
			t.Fatal("duplicate charge")
		}
	}
	if spin(r.Limit, r.Fee) != -1 {
		t.Fatal("exceeded cap")
	}
	saved, err := db.LoadPlayer(context.Background(), 1)
	if err != nil || saved.Achievements.WheelSpins != r.Limit || saved.Achievements.WheelMisses != e.ach.WheelMisses || saved.Gold != e.Gold {
		t.Fatal("save mismatch", err)
	}
	for i, row := range saved.Achievements.WheelHistory {
		if row.Spin != r.Limit-i || row.Day != dailyDate(now) || row.Fee != r.Fee || row.Gold+row.Exp == 0 {
			t.Fatal("paid history", i, row)
		}
	}
	now = now.Add(time.Second)
	e.ach.WheelMisses = r.Pity - 1
	if i := spin(0, 0); i < 0 || !r.Prizes[i].Jackpot || e.ach.WheelSpins != 1 {
		t.Fatal("midnight carry", i)
	}
	h := e.ach.WheelHistory
	if !h[0].Pity || !h[0].Jackpot || h[0].Fee != 0 || h[0].Spin != 1 || h[0].Day != dailyDate(now) || h[1] != saved.Achievements.WheelHistory[0] {
		t.Fatal("midnight history", h)
	}
}
