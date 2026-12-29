package store

import (
	"context"
	"path/filepath"
	"testing"
)

func TestWarehouseLegacyMigrationAndRollback(t *testing.T) {
	ctx := context.Background()
	path := filepath.Join(t.TempDir(), "legacy.db")
	old := legacyDB(t, path, 16)
	acc := Account{ID: 1}
	_, err := old.Exec(`PRAGMA user_version=16;
 INSERT INTO accounts(id,username,password_hash) VALUES(1,'keeper','test');
 INSERT INTO player_data(account_id,data) VALUES(1,'{"accountId":1,"gold":50,"vault":[{"slot":39,"tplId":101,"count":4}]}');`)
	if err != nil {
		t.Fatal(err)
	}
	old.Close()
	s := openTemp(t, path)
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
