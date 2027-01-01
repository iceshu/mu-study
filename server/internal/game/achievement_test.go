package game

import (
	"context"
	"path/filepath"
	"sync/atomic"
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestAchievementLifecycle(t *testing.T) {
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	if len(w.content.Achievements) != 40+maxRebirth+3+2 {
		t.Fatal("missing catalog")
	}
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, filepath.Join(t.TempDir(), "progress.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	acc, err := db.Create(ctx, "champion", "fixture", 1)
	if err != nil {
		t.Fatal(err)
	}
	w.players = db
	e := &Entity{ID: 1, AccountID: acc.ID, Kind: "player", Class: 1, Name: "champion", Level: 1}
	w.recompute(e, true)
	if w.equipTitle(e, 10) == "" {
		t.Fatal("equipped locked title")
	}
	e.ach.Kills = 99
	now := time.Now()
	mob := &Entity{ID: 2, Kind: "monster", TplID: -1}
	w.killMonster(mob, e, now)
	w.killMonster(mob, e, now)
	if e.ach.Kills != 100 {
		t.Fatal(e.ach)
	}
	req := proto.DailyClaim{Kind: "signin", ID: 1, Date: dailyDate(now)}
	if !w.claimDaily(e, req, now).OK || w.claimDaily(e, req, now).OK || e.ach.Signs != 1 || e.ach.Earned != e.Gold {
		t.Fatal(e.ach)
	}
	gold := e.Gold
	if fresh, msg := w.settleAchievements(e); len(fresh) != 2 || msg == "" {
		t.Fatal("claim all", fresh, msg)
	}
	w.grantAchievements(e)
	if fresh, _ := w.settleAchievements(e); fresh != nil {
		t.Fatal("duplicate claim", fresh)
	}
	if e.Gold != gold+2000 {
		t.Fatal("duplicate or missing reward", gold, e.Gold)
	}
	def := e.Def
	if w.equipTitle(e, 10) != "" || e.Def != def+1 {
		t.Fatal("bonus", e.Def)
	}
	data, err := db.LoadPlayer(ctx, acc.ID)
	if err != nil {
		t.Fatal(err)
	}
	other := &Entity{ID: 3, AccountID: acc.ID}
	w.applyPlayerData(other, data)
	w.grantAchievements(other)
	if other.ach != e.ach || other.Gold != e.Gold || other.Def != e.Def {
		t.Fatal("reload", other.ach, other.Gold, other.Def)
	}
	if w.equipTitle(other, 0) != "" || other.Def != def {
		t.Fatal("unequip")
	}
}

func TestAchievementWriteFailureDoesNotGrant(t *testing.T) {
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	w.players = failingBagStore{store.NewMemory()}
	e := &Entity{ID: 1, AccountID: 1, Kind: "player", Level: 30}
	w.grantAchievements(e)
	if e.ach.Unlocked != 0 || e.Gold != 0 || e.Inv[0].Count != 0 {
		t.Fatal("failed grant escaped staged transaction")
	}
	w.players = nil
	w.grantAchievements(e)
	if e.Gold != 4000 || e.Inv[0].Count != 1 {
		t.Fatal("grant not retried")
	}
}

func TestAchievementDeferredGemAndRank(t *testing.T) {
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	e := &Entity{Kind: "player", Level: 30}
	for i := range e.Inv {
		e.Inv[i] = Item{TplID: 999, Count: 1}
	}
	w.grantAchievements(e)
	if e.ach.PendingGems != 1 || e.Gold != 4000 {
		t.Fatal(e.ach, e.Gold)
	}
	if fresh, msg := w.settleAchievements(e); fresh != nil || msg == "" || e.ach.PendingGems != 1 {
		t.Fatal("full inventory claim", fresh, msg)
	}
	e.Inv[0] = Item{}
	if fresh, msg := w.settleAchievements(e); fresh == nil || len(fresh) != 0 || msg == "" || e.ach.PendingGems != 0 {
		t.Fatal("deferred-only claim", fresh, msg)
	}
	e.ach.Rank = 5
	w.grantAchievements(e)
	w.grantAchievements(e)
	if e.ach.PendingGems != 0 || e.Inv[0].TplID != tplBless || e.Inv[0].Count != 1 || e.Gold != 9000 {
		t.Fatal(e.ach, e.Inv[0], e.Gold)
	}
}
