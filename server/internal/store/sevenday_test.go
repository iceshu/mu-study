package store

import (
	"path/filepath"
	"testing"
	"time"
)

func TestSevenCharacterAgeMigration(t *testing.T) {
	path := filepath.Join(t.TempDir(), "v19.db")
	old := legacyDB(t, path, 19)
	_, err := old.Exec(`PRAGMA user_version=19;
 INSERT INTO accounts(id,username,password_hash) VALUES(1,'owner','fixture');
 INSERT INTO characters(id,owner,slot,username,created_at) VALUES
 (2,1,1,'old','2025-12-31 15:59:59'),(3,1,2,'unknown','');`)
	if err != nil {
		t.Fatal(err)
	}
	old.Close()
	db := openTemp(t, path)
	defer db.Close()
	c, err := db.SelectCharacter(1, 2)
	if err != nil || c.Created != time.Date(2025, 12, 31, 15, 59, 59, 0, time.UTC).Unix() {
		t.Fatal(c, err)
	}
	unknown, err := db.SelectCharacter(1, 3)
	if err != nil || unknown.Created != 0 {
		t.Fatal("expected first-login fallback", unknown, err)
	}
}
