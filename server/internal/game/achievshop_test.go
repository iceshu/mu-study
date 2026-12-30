package game

import (
	"mirserver/internal/store"
	"sync/atomic"
	"testing"
)

func TestAchievementShop(t *testing.T) {
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	wallet := w.content.AchievShop.wallet
	e := &Entity{Kind: "player", ID: 1, AccountID: 1, Level: 30, HP: 100, Class: 1}
	w.grantAchievements(e)
	w.grantAchievements(e)
	if v := wallet(e); v.Balance != 20 || v.Lifetime != 20 || v.Tier != 1 {
		t.Fatal(v)
	}
	if msg := w.buyAchievement(e, 1); wallet(e).Balance != 0 || e.Inv[0].Count+e.Inv[1].Count != 2 {
		t.Fatal(msg, e.Inv)
	}
	before := *e
	w.buyAchievement(e, 1)
	if e.ach != before.ach || e.Inv[0].Count != before.Inv[0].Count {
		t.Fatal("overdraft")
	}
	e.ach.Unlocked = 1<<9 - 1
	w.buyAchievement(e, 61)
	if wallet(e).Balance != 70 {
		t.Fatal("tier bypass")
	}
	e.ach.Unlocked = 1<<10 - 1
	if msg := w.buyAchievement(e, 61); wallet(e).Balance != 10 || wallet(e).Tier != 2 || w.equipTitle(e, 61) != "" {
		t.Fatal(msg, wallet(e))
	}
	e.ach.Unlocked |= 1<<25 - 1
	w.buyAchievement(e, 61)
	if v := wallet(e); v.Lifetime != 250 || v.Balance != 160 || v.Tier != 3 {
		t.Fatal("repeat title or self-funding", v)
	}
	w.buyAchievement(e, 62)
	if wallet(e).Balance != 10 || w.equipTitle(e, 62) != "" {
		t.Fatal(wallet(e))
	}
}

func TestAchievementShopRollback(t *testing.T) {
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	e := &Entity{Kind: "player", ID: 1, AccountID: 1, HP: 100, Class: 1}
	e.ach.Unlocked = 1023
	before := e.ach
	w.players = failingBagStore{store.NewMemory()}
	w.buyAchievement(e, 1)
	w.buyAchievement(e, 61)
	if e.ach != before || e.Inv[0].Count != 0 {
		t.Fatal("failed writes leaked")
	}
	w.players = nil
	for i := range e.Inv {
		e.Inv[i] = Item{TplID: 999, Count: 1}
	}
	w.buyAchievement(e, 1)
	w.buyAchievement(e, 999)
	if e.ach != before {
		t.Fatal("invalid or full bag charged")
	}
}
