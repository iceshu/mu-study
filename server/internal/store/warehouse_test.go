package store

import (
	"context"
	"path/filepath"
	"testing"
)

func TestWarehouseLegacyMigrationAndRollback(t *testing.T) {
	ctx := context.Background()
	path := filepath.Join(t.TempDir(), "legacy.db")
	s := openTemp(t, path)
	acc, err := s.Create(ctx, "keeper", "test", 1)
	if err != nil {
		t.Fatal(err)
	}
	if err = s.SavePlayer(ctx, PlayerData{AccountID: acc.ID, Gold: 50}); err != nil {
		t.Fatal(err)
	}
	_, err = s.db.Exec(`DROP TABLE warehouse; PRAGMA user_version=16;
 UPDATE player_data SET data=json_set(data,'$.vault',json('[{"slot":39,"tplId":101,"count":4}]'));`)
	if err != nil {
		t.Fatal(err)
	}
	s.Close()
	s = openTemp(t, path)
	defer s.Close()
	p, err := s.LoadPlayer(ctx, acc.ID)
	if err != nil || len(p.Vault) != 1 || p.Vault[0].Slot != 39 || p.Vault[0].TplID != 101 || p.VaultCapacity != 40 {
		t.Fatal(p, err)
	}
	_, err = s.db.Exec(`CREATE TRIGGER fail_second_write BEFORE UPDATE ON player_data BEGIN SELECT RAISE(ABORT,'rollback'); END;`)
	if err != nil {
		t.Fatal(err)
	}
	p.Vault = nil
	p.Gold = 0
	p.VaultGold = 50
	if err = s.SaveWarehouse(ctx, p); err == nil {
		t.Fatal("expected failure")
	}
	p, err = s.LoadPlayer(ctx, acc.ID)
	if err != nil || len(p.Vault) != 1 || p.VaultGold != 0 || p.Gold != 50 || p.VaultRevision != 1 {
		t.Fatal("partial commit", p, err)
	}
}
