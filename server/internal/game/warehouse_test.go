package game

import (
	"context"
	"path/filepath"
	"testing"

	"mirserver/internal/store"
)

func warehouseWorld(t *testing.T) (*World, *Entity) {
	t.Helper()
	w := &World{mapID: "lorencia", content: loadTestContent(t), entities: map[int64]*Entity{2: {ID: 2, Kind: "npc", TplID: 2, X: 10, Y: 10}}}
	e := &Entity{AccountID: 1, Name: "first", Kind: "player", Class: 1, Level: 10, X: 10, Y: 10}
	return w, e
}

func TestWarehouseRules(t *testing.T) {
	w, e := warehouseWorld(t)
	c := w.content.Warehouse
	if c.Initial != 40 || c.Maximum != 120 || c.Step != 20 || c.Cost != 100000 || c.GoldCap != 2000000000 {
		t.Fatal(c)
	}
	e.Gold = 4 * c.Cost
	for _, op := range []vaultOp{vaultOpen, vaultPut, vaultTake, vaultDeposit, vaultWithdraw, vaultExpand} {
		e.X = 10 + talkRange + 1
		if got := w.vaultDo(e, 2, 1, op); got != msgTooFar {
			t.Fatal(op, got)
		}
		e.X = 10
		w.mapID = "devias"
		if got := w.vaultDo(e, 2, 1, op); got != msgNotFound {
			t.Fatal(op, got)
		}
		w.mapID = "lorencia"
	}
	for i := 0; i < 40; i++ {
		e.Vault[i] = Item{TplID: 3, Count: 1}
		e.Inv[i] = Item{TplID: 3, Count: 1}
	}
	if w.vaultDo(e, 2, 0, vaultPut) != msgVaultFull || w.vaultDo(e, 2, 0, vaultTake) != msgBagFull || e.Inv[0].Count != 1 || e.Vault[0].Count != 1 {
		t.Fatal("full move changed inventory")
	}
	for _, want := range []int{60, 80, 100, 120} {
		before := e.Gold
		if w.vaultDo(e, 2, 0, vaultExpand) != "" || e.VaultCapacity != want || e.Gold != before-c.Cost {
			t.Fatal("expand", want)
		}
	}
	if w.vaultDo(e, 2, 0, vaultExpand) == "" || e.Gold != 0 {
		t.Fatal("over cap")
	}
	e.VaultCapacity = 40
	if w.vaultDo(e, 2, 0, vaultExpand) == "" || e.VaultCapacity != 40 {
		t.Fatal("unpaid expansion")
	}
	e.Gold = c.GoldCap + 1
	for _, n := range []int{-1, 0, c.GoldCap + 1} {
		if w.vaultDo(e, 2, n, vaultDeposit) == "" || w.vaultDo(e, 2, n, vaultWithdraw) == "" {
			t.Fatal(n)
		}
	}
	if w.vaultDo(e, 2, c.GoldCap, vaultDeposit) != "" || w.vaultDo(e, 2, 1, vaultDeposit) == "" || e.Gold != 1 || e.VaultGold != c.GoldCap {
		t.Fatal("gold ceiling")
	}
}

func TestWarehouseAtomicReconnectAndSharing(t *testing.T) {
	ctx := context.Background()
	w, e := warehouseWorld(t)
	path := filepath.Join(t.TempDir(), "warehouse.db")
	db, err := store.OpenSQLite(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	acc, err := db.Create(ctx, "warehouse", "test", 1)
	if err != nil {
		t.Fatal(err)
	}
	w.players = db
	e.AccountID = acc.ID
	e.Gold = 100123
	e.Inv[0] = Item{TplID: 3, Count: 1, Luck: true, Level: 5}
	if w.vaultDo(e, 2, 0, vaultPut) != "" || w.vaultDo(e, 2, 123, vaultDeposit) != "" || w.vaultDo(e, 2, 0, vaultExpand) != "" {
		t.Fatal("initial moves")
	}
	db.Close() // no disconnect/autosave: committed actions must already survive
	if w.vaultDo(e, 2, 0, vaultTake) == "" || w.vaultDo(e, 2, 123, vaultWithdraw) == "" || e.Gold != 0 || !slotEmpty(e.Inv[0]) || !e.Vault[0].Luck || e.VaultGold != 123 {
		t.Fatal("failed save leaked state")
	}
	db, err = store.OpenSQLite(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	w.players = db
	p, err := db.LoadPlayer(ctx, acc.ID)
	if err != nil || len(p.Inventory) != 0 || p.Gold != 0 || p.VaultGold != 123 || p.VaultCapacity != 60 {
		t.Fatal(p, err)
	}
	// This realm has one active character document per account. Replace it with
	// another character, without copying any warehouse fields into the new save.
	if err = db.SavePlayer(ctx, store.PlayerData{AccountID: acc.ID, Name: "second", Class: 2, Level: 10, MapID: "lorencia", X: 10, Y: 10}); err != nil {
		t.Fatal(err)
	}
	second := &Entity{AccountID: acc.ID}
	if ok, err := w.loadPlayerInto(second); !ok || err != nil || second.Name != "second" || second.VaultCapacity != 60 || second.VaultGold != 123 || !second.Vault[0].Luck {
		t.Fatal("sharing", err)
	}
	if w.vaultDo(second, 2, 0, vaultTake) != "" || w.vaultDo(second, 2, 123, vaultWithdraw) != "" || second.Gold != 123 || !second.Inv[0].Luck || second.Inv[0].Level != 5 {
		t.Fatal("withdraw")
	}
	if w.vaultDo(e, 2, 0, vaultTake) == "" || !slotEmpty(e.Inv[0]) {
		t.Fatal("stale character withdrew twice")
	}
	p, err = db.LoadPlayer(ctx, acc.ID)
	if err != nil || len(p.Vault) != 0 || p.VaultGold != 0 || len(p.Inventory) != 1 || p.Gold != 123 {
		t.Fatal("duplicate or lost", p, err)
	}
}
