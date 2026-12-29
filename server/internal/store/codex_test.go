package store

import (
	"path/filepath"
	"testing"
)

func TestV25CodexMigration(t *testing.T) {
	path := filepath.Join(t.TempDir(), "v24.db")
	old := legacyDB(t, path, 24)
	_, err := old.Exec(`PRAGMA user_version=24;
		INSERT INTO characters(id,username,class_id) VALUES(1,'legacy',1),(2,'existing',1);
		INSERT INTO player_data(account_id,data,last_seen) VALUES
		(1,'{"gold":123,"quests":{"1":{"kills":{"5":7}}}}',456),
		(2,'{"codex":{"rewards":3}}',789);`)
	old.Close()
	if err != nil {
		t.Fatal(err)
	}
	db := openTemp(t, path)
	defer db.Close()
	var valid int
	err = db.db.QueryRow(`SELECT count(*) FROM player_data WHERE
		(account_id=1 AND json_extract(data,'$.codex')='{}' AND last_seen=456 AND
		 json_extract(data,'$.gold')=123 AND json_extract(data,'$.quests.1.kills.5')=7)
		OR (account_id=2 AND json_extract(data,'$.codex.rewards')=3)`).Scan(&valid)
	if err != nil || valid != 2 {
		t.Fatal("migration lost legacy evidence or existing progress", valid, err)
	}
}
