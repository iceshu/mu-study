package store

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"path/filepath"
	"reflect"
	"testing"
	"time"
)

func legacyDB(t *testing.T, path string, version int) *sql.DB {
	t.Helper()
	db, err := sql.Open("sqlite", path)
	if err != nil {
		t.Fatal(err)
	}
	for _, sql := range migrations[:version] {
		if _, err = db.Exec(sql); err != nil {
			t.Fatal(err)
		}
	}
	return db
}

func TestV18KeepsIdentityAndDocuments(t *testing.T) {
	path := filepath.Join(t.TempDir(), "legacy.db")
	old := legacyDB(t, path, 17)
	p := samplePlayer(42)
	blob, _ := json.Marshal(p)
	if _, err := old.Exec(`PRAGMA user_version=17; INSERT INTO accounts(id,username,password_hash,class_id) VALUES(42,'login','test',2),(43,'ally','test',1);
 INSERT INTO player_data(account_id,data,last_seen) VALUES(42,?,789);
 INSERT INTO mails(account_id,title) VALUES(42,'gift');INSERT INTO warehouse VALUES(42,50,123,'[]',4);
 INSERT INTO friend_pair VALUES(42,43,-1,0,11); INSERT INTO mentorship VALUES(42,'{}');`, string(blob)); err != nil {
		t.Fatal(err)
	}
	old.Close()
	db := openTemp(t, path)
	defer db.Close()
	ctx := context.Background()
	var raw string
	if err := db.db.QueryRow(`SELECT data FROM player_data WHERE account_id=42`).Scan(&raw); err != nil || raw != string(blob) {
		t.Fatal("changed document", err)
	}
	p.LastSeen = 789
	p.VaultGold = 123
	p.VaultRevision = 4
	p.VaultCapacity = 50
	p.Vault = []InvSlot{}
	if got, err := db.LoadPlayer(ctx, 42); err != nil || !reflect.DeepEqual(got, p) {
		t.Fatal(got, err)
	}
	if a, err := db.GetByUsername(ctx, "login"); err != nil || a.PasswordHash != "test" || a.ID != 42 {
		t.Fatal(a, err)
	}
	if c, err := db.SelectCharacter(42, 42); err != nil || c.Name != "hero" || c.Slot != 1 {
		t.Fatal(c, err)
	}
	if id, _, err := db.FriendTarget("hero"); err != nil || id != 42 {
		t.Fatal(id, err)
	}
	if m, err := db.ListMails(ctx, 42, 10); err != nil || len(m) != 1 || m[0].Title != "gift" {
		t.Fatal(m, err)
	}
	var bad int
	if err := db.db.QueryRow(`SELECT count(*) FROM pragma_foreign_key_check`).Scan(&bad); err != nil || bad != 0 {
		t.Fatal(bad, err)
	}
}

func TestCharacterRulesAndSharedWarehouse(t *testing.T) {
	db := openTemp(t, filepath.Join(t.TempDir(), "multi.db"))
	defer db.Close()
	ctx := context.Background()
	a, _ := db.Create(ctx, "alice", "test", 0)
	b, _ := db.Create(ctx, "bob", "test", 0)
	now := time.Unix(100000, 0)
	run := func(owner int64, action string, c Character, ok bool) []Character {
		t.Helper()
		rows, err := db.Characters(owner, action, c, now, 24*time.Hour)
		if (err == nil) != ok {
			t.Fatal(action, c, err)
		}
		return rows
	}
	var rows []Character
	for i, name := range []string{"晨光", "Alpha", "Omega", "Hero"} {
		rows = run(a.ID, "create", Character{Slot: i + 1, Name: name, Class: 1}, true)
	}
	if len(rows) != 4 {
		t.Fatal(rows)
	}
	run(a.ID, "create", Character{Slot: 5, Name: "extra", Class: 1}, false)
	run(b.ID, "create", rows[0], false)
	run(b.ID, "create", Character{Slot: 1, Name: "bad name", Class: 1}, false)
	first, second := rows[0], rows[1]
	if _, err := db.SelectCharacter(b.ID, first.ID); err == nil {
		t.Fatal("foreign character")
	}
	p := PlayerData{AccountID: first.ID, Name: first.Name, Gold: 5, VaultGold: 81, VaultCapacity: 40, Vault: []InvSlot{{TplID: 1, Count: 2}}}
	if err := db.SaveWarehouse(ctx, p); err != nil {
		t.Fatal(err)
	}
	q, err := db.LoadPlayer(ctx, second.ID)
	if !errors.Is(err, ErrNotFound) || q.VaultGold != 81 || len(q.Vault) != 1 || q.Gold != 0 {
		t.Fatal(q, err)
	}
	q.AccountID = second.ID
	q.Name = second.Name
	q.Gold = 80
	q.VaultGold = 1
	if err = db.SaveWarehouse(ctx, q); err != nil {
		t.Fatal(err)
	}
	if err = db.SaveWarehouse(ctx, p); err == nil {
		t.Fatal("stale shared vault")
	}
	if got, err := db.LoadPlayer(ctx, first.ID); err != nil || got.Gold != 5 || got.VaultGold != 1 {
		t.Fatal(got, err)
	}
	run(b.ID, "delete", first, false)
	run(a.ID, "delete", first, true)
	if _, err = db.SelectCharacter(a.ID, first.ID); err == nil {
		t.Fatal("pending delete entered")
	}
	run(a.ID, "restore", first, true)
	run(a.ID, "delete", first, true)
	now = now.Add(24 * time.Hour)
	run(a.ID, "restore", first, false)
	rows = run(a.ID, "create", Character{Slot: 1, Name: "fresh", Class: 2}, true)
	if rows[0].ID == first.ID {
		t.Fatal("reused ID")
	}
	run(b.ID, "create", first, false)
}
