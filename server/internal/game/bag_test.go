package game

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"testing"

	"mirserver/internal/store"
)

type failingBagStore struct{ *store.MemoryStore }

func (f failingBagStore) SavePlayer(context.Context, store.PlayerData) error {
	return errors.New("disk failure")
}

func TestBagDiscardValidation(t *testing.T) {
	w := &World{}
	e := &Entity{AccountID: 1, Gold: 12345}
	e.Inv[0] = Item{TplID: 101, Count: 9}
	other := &Entity{}
	other.Inv[0] = Item{TplID: 101, Count: 8}
	for _, c := range []struct{ slot, count int }{{-1, 1}, {40, 1}, {80, 1}, {0, 0}, {0, -1}, {0, 10}, {1, 1}} {
		if ok, _ := w.tryDiscard(e, c.slot, c.count); ok || e.Inv[0].Count != 9 || e.Gold != 12345 {
			t.Fatalf("invalid discard %+v changed state", c)
		}
	}
	if ok, _ := w.tryDiscard(nil, 0, 1); ok {
		t.Fatal("nil accepted")
	}
	e.Dead = true
	if ok, _ := w.tryDiscard(e, 0, 1); ok {
		t.Fatal("dead accepted")
	}
	e.Dead = false
	w.players = failingBagStore{store.NewMemory()}
	if ok, _ := w.tryDiscard(e, 0, 1); ok || e.Inv[0].Count != 9 {
		t.Fatal("failed save consumed item")
	}
	w.players = store.NewMemory()
	if ok, _ := w.tryDiscard(e, 0, 3); !ok || e.Inv[0].Count != 6 || e.Gold != 12345 || other.Inv[0].Count != 8 {
		t.Fatal("partial discard")
	}
	if ok, _ := w.tryDiscard(e, 0, 6); !ok || !slotEmpty(e.Inv[0]) {
		t.Fatal("whole discard")
	}
	saved, err := w.players.LoadPlayer(context.Background(), 1)
	if err != nil || len(saved.Inventory) != 0 || saved.Gold != 12345 {
		t.Fatalf("discard not saved: %+v %v", saved, err)
	}
}

func TestBagConfigurableRules(t *testing.T) {
	w := &World{content: &Content{Bag: BagConfig{Initial: 32, Step: 8, Maximum: 44, Cost: 7}}}
	e := &Entity{Gold: 14}
	w.applyPlayerData(e, store.PlayerData{Gold: 14})
	if bagCapacity(e) != 32 {
		t.Fatal("configured initial ignored")
	}
	for _, want := range []int{40, 44} {
		if ok, _ := w.tryExpandBag(e); !ok || bagCapacity(e) != want {
			t.Fatal("configured step/maximum ignored")
		}
	}
	sync := w.inventorySyncOf(e)
	if e.Gold != 0 || sync.Maximum != 44 || sync.ExpandCost != 7 || sync.ExpandStep != 8 {
		t.Fatal("configured price/sync ignored")
	}
	if ok, _ := w.tryExpandBag(e); ok {
		t.Fatal("configured cap ignored")
	}
	path := filepath.Join(t.TempDir(), "invalid.yaml")
	for _, text := range []string{"initial: 0\nstep: 8\nmaximum: 80\ncost: 1", "initial: 40\nstep: 0\nmaximum: 80\ncost: 1", "initial: 40\nstep: 8\nmaximum: 81\ncost: 1", "initial: 40\nstep: 8\nmaximum: 80\ncost: -1"} {
		if err := os.WriteFile(path, []byte(text), 0600); err != nil {
			t.Fatal(err)
		}
		if _, err := loadBagConfig(path); err == nil {
			t.Fatal("bad config accepted")
		}
	}
}

func TestBagExpandPersistAndLimits(t *testing.T) {
	cfg, err := loadBagConfig(filepath.Join(moduleRoot(t), "configs/bag.yaml"))
	if err != nil || cfg != defaultBagConfig() {
		t.Fatalf("config %+v %v", cfg, err)
	}
	path := filepath.Join(t.TempDir(), "bag.db")
	db, err := store.OpenSQLite(context.Background(), path)
	if err != nil {
		t.Fatal(err)
	}
	account, err := db.Create(context.Background(), "bag-test", "test-only-hash", 1)
	if err != nil {
		t.Fatal(err)
	}
	w := &World{players: db, content: loadTestContent(t)}
	e := &Entity{AccountID: account.ID, Kind: "player", Gold: cfg.Cost * 5}
	for i := 0; i < 40; i++ {
		e.Inv[i] = Item{TplID: 1, Count: 1}
	}
	if w.canFit(e, 1, 1) {
		t.Fatal("locked slots usable")
	}
	for _, capacity := range []int{48, 56, 64, 72, 80} {
		if ok, msg := w.tryExpandBag(e); !ok || bagCapacity(e) != capacity {
			t.Fatalf("expand %d: %s", capacity, msg)
		}
	}
	if e.Gold != 0 || !w.canFit(e, 1, 1) {
		t.Fatal("price or expanded slots")
	}
	if ok, _ := w.tryExpandBag(e); ok || e.Gold != 0 {
		t.Fatal("over cap")
	}
	e.Inv[79] = Item{TplID: 101, Count: 7}
	if err := w.persistBag(e); err != nil {
		t.Fatal(err)
	}
	db.Close()
	db, err = store.OpenSQLite(context.Background(), path)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	data, err := db.LoadPlayer(context.Background(), account.ID)
	if err != nil {
		t.Fatal(err)
	}
	restored := &Entity{}
	w.applyPlayerData(restored, data)
	if bagCapacity(restored) != 80 || restored.Inv[79].Count != 7 || restored.Gold != 0 || len(w.inventorySyncOf(restored).Slots) != 80 {
		t.Fatal("restart lost capacity/content/gold")
	}
	poor := &Entity{AccountID: 43, Gold: cfg.Cost - 1}
	if ok, _ := w.tryExpandBag(poor); ok || bagCapacity(poor) != 40 || poor.Gold != cfg.Cost-1 {
		t.Fatal("insufficient funds mutated")
	}
	poor.Gold = cfg.Cost
	w.players = failingBagStore{store.NewMemory()}
	if ok, _ := w.tryExpandBag(poor); ok || bagCapacity(poor) != 40 || poor.Gold != cfg.Cost {
		t.Fatal("save failure did not roll back")
	}
	w.applyPlayerData(restored, store.PlayerData{})
	if bagCapacity(restored) != 40 {
		t.Fatal("legacy save default")
	}
}
