package store

import (
	"context"
	"path/filepath"
	"testing"
)

func TestSpeedMigrationKeepsBossTimesAndFence(t *testing.T) {
	path := filepath.Join(t.TempDir(), "legacy.db")
	old := legacyDB(t, path, 46)
	if _, err := old.Exec(`PRAGMA user_version=46;
 INSERT INTO bossrush VALUES('2026-12-28',42,1234);
 INSERT INTO bossrush_clock VALUES(1,'2026-12-28');`); err != nil {
		t.Fatal(err)
	}
	if err := old.Close(); err != nil {
		t.Fatal(err)
	}
	db, err := OpenSQLite(context.Background(), path)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	if err := db.RecordRush(BossRush, "2026-12-21", 1, 42); err != nil {
		t.Fatal(err)
	}
	var count, ms int
	if err := db.db.QueryRow(`SELECT count(*),sum(ms) FROM weekly_speed WHERE event='boss' AND id=42`).Scan(&count, &ms); err != nil || count != 1 || ms != 1234 {
		t.Fatal(count, ms, err)
	}
}
