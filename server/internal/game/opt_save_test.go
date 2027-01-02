package game

import (
	"context"
	"fmt"
	"sync/atomic"
	"testing"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/store"
)

// countingPlayers wraps MemoryStore and counts SavePlayer calls.
type countingPlayers struct {
	inner *store.MemoryStore
	n     atomic.Int64
}

func newCountingPlayers() *countingPlayers {
	return &countingPlayers{inner: store.NewMemory()}
}

func (c *countingPlayers) SavePlayer(ctx context.Context, data store.PlayerData) error {
	c.n.Add(1)
	return c.inner.SavePlayer(ctx, data)
}

func (c *countingPlayers) LoadPlayer(ctx context.Context, accountID int64) (store.PlayerData, error) {
	return c.inner.LoadPlayer(ctx, accountID)
}

func (c *countingPlayers) ListPlayers(ctx context.Context) ([]store.PlayerData, error) {
	return c.inner.ListPlayers(ctx)
}

func (c *countingPlayers) saves() int64 { return c.n.Load() }

func bindPlayer(w *World, e *Entity, sess *net.Session) {
	e.Kind = "player"
	e.sess = sess
	w.entities[e.ID] = e
	w.grid.Add(e.ID, e.X, e.Y)
	w.bySession[sess.ID()] = e.ID
}

func TestCriticalOpsSaveImmediately(t *testing.T) {
	db := newCountingPlayers()
	w := newLorenciaWorld(t)
	w.UseStore(db)

	callWorld(t, w, func(w *World) error {
		sess := &net.Session{}
		shop, _, ok := w.findNPC(2)
		if !ok {
			return fmt.Errorf("potion npc missing")
		}
		chaos, _, ok := w.findNPC(5)
		if !ok {
			return fmt.Errorf("chaos npc missing")
		}
		hero := &Entity{
			ID: w.allocID(), Name: "saver", Kind: "player",
			X: shop.X, Y: shop.Y, AccountID: 42, SpawnIdx: -1,
		}
		initPlayer(hero)
		hero.Class = classWarrior
		hero.Gold = 100_000
		bindPlayer(w, hero, sess)

		before := db.saves()
		hero.Inv[0] = Item{TplID: 3, Count: 1, Level: 0}
		hero.Inv[1] = Item{TplID: tplBless, Count: 2}
		w.rnd = alwaysLow
		w.handleEnhance(sess, 1, 0, 1)
		if db.saves() != before+1 {
			return fmt.Errorf("enhance success saves=%d\u2192%d", before, db.saves())
		}
		if hero.Inv[0].Level != 1 {
			return fmt.Errorf("enhance success level=%d", hero.Inv[0].Level)
		}

		before = db.saves()
		hero.Inv[0].Level = 6
		hero.Inv[2] = Item{TplID: tplSoul, Count: 2}
		w.rnd = alwaysHigh
		w.handleEnhance(sess, 2, 0, 2)
		if db.saves() != before+1 {
			return fmt.Errorf("enhance fail saves=%d\u2192%d", before, db.saves())
		}
		if hero.Inv[0].Level != 6 {
			return fmt.Errorf("enhance fail level=%d want 6", hero.Inv[0].Level)
		}

		before = db.saves()
		hero.X, hero.Y = chaos.X, chaos.Y
		w.grid.Move(hero.ID, hero.X, hero.Y)
		hero.Inv[3] = Item{TplID: tplChaos, Count: 1}
		hero.Inv[4] = Item{TplID: 3, Count: 1, Level: 4}
		hero.Inv[5] = Item{TplID: tplBless, Count: 1}
		w.rnd = alwaysHigh
		w.handleChaos(sess, 3, 5, []int{3, 4, 5})
		if db.saves() != before+1 {
			return fmt.Errorf("chaos saves=%d\u2192%d", before, db.saves())
		}

		before = db.saves()
		hero.X, hero.Y = shop.X, shop.Y
		w.grid.Move(hero.ID, hero.X, hero.Y)
		w.handleShopBuy(sess, 4, 2, 101, 1)
		if db.saves() != before+1 || bagCount(hero, 101) < 1 {
			return fmt.Errorf("buy saves=%d\u2192%d potions=%d", before, db.saves(), bagCount(hero, 101))
		}

		before = db.saves()
		slot := -1
		for i, it := range hero.Inv {
			if it.TplID == 101 {
				slot = i
				break
			}
		}
		if slot < 0 {
			return fmt.Errorf("potion slot missing")
		}
		count := hero.Inv[slot].Count
		w.handleShopSell(sess, 5, 2, slot, count)
		if db.saves() != before+1 || bagCount(hero, 101) != 0 {
			return fmt.Errorf("sell saves=%d\u2192%d left=%d", before, db.saves(), bagCount(hero, 101))
		}

		before = db.saves()
		if res := w.acceptQuest(hero, 1); !res.OK {
			return fmt.Errorf("accept quest %+v", res)
		}
		hero.Quests[1].Kills = map[int]int{1: 10}
		w.handleQuestComplete(sess, 6, 1)
		if db.saves() <= before || !hero.Quests[1].Done {
			return fmt.Errorf("quest saves=%d\u2192%d done=%v", before, db.saves(), hero.Quests[1].Done)
		}
		return nil
	})
}

func TestDirtyPickupAutosaveThrottle(t *testing.T) {
	db := newCountingPlayers()
	w := newCombatWorld(t)
	content := loadTestContent(t)
	w.UseStore(db)

	callWorld(t, w, func(w *World) error {
		w.content = content
		sess := &net.Session{}
		hero := &Entity{
			ID: w.allocID(), Name: "picker", Kind: "player",
			X: 32, Y: 32, AccountID: 7, SpawnIdx: -1,
		}
		initPlayer(hero)
		bindPlayer(w, hero, sess)
		hero.lastSave = time.Now()
		base := db.saves()

		for i := range 10 {
			dropID := w.allocID()
			w.drops[dropID] = &Drop{
				ID: dropID, TplID: 0, Count: 1,
				X: 32, Y: 32, Expire: time.Now().Add(time.Minute),
			}
			w.handlePickUp(sess, uint32(i+1), dropID, true)
		}
		if !hero.dirty {
			return fmt.Errorf("expected dirty after pickups")
		}
		if hero.Gold != 10 {
			return fmt.Errorf("gold=%d after 10 pickups", hero.Gold)
		}
		if db.saves() != base {
			return fmt.Errorf("pickup must not save immediately, saves=%d\u2192%d", base, db.saves())
		}

		now := hero.lastSave
		w.tickAutosave(now.Add(29 * time.Second))
		if db.saves() != base {
			return fmt.Errorf("dirty save before 30s, saves=%d\u2192%d", base, db.saves())
		}
		w.tickAutosave(now.Add(30 * time.Second))
		if db.saves() != base+1 {
			return fmt.Errorf("dirty save at 30s, saves=%d\u2192%d", base, db.saves())
		}
		if hero.dirty {
			return fmt.Errorf("dirty not cleared after save")
		}

		hero.Gold = 99
		hero.lastSave = now
		w.tickAutosave(now.Add(30 * time.Second))
		if db.saves() != base+1 {
			return fmt.Errorf("clean player saved early, saves=%d", db.saves())
		}
		return nil
	})
}
