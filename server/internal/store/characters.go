package store

import (
	"errors"
	"regexp"
	"time"
)

// v18. Legacy gameplay account_id fields now reference characters.id, including
// market escrow, inbox, mentorship and friendships. Keep their exact values.
// Rename the FK parent (SQLite retargets references), then rebuild the two
// account-owned tables. No character JSON is decoded or rewritten here.
const characterMigration = `
ALTER TABLE accounts RENAME TO characters;
CREATE TABLE accounts(id INTEGER PRIMARY KEY AUTOINCREMENT, username TEXT UNIQUE NOT NULL,password_hash TEXT NOT NULL,class_id INTEGER NOT NULL DEFAULT 1,created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP);
INSERT INTO accounts SELECT id,username,password_hash,class_id,created_at FROM characters;
ALTER TABLE characters DROP COLUMN password_hash;
ALTER TABLE characters ADD COLUMN owner INTEGER REFERENCES accounts(id);
ALTER TABLE characters ADD COLUMN slot INTEGER CHECK(slot BETWEEN 1 AND 4);
ALTER TABLE characters ADD COLUMN delete_at INTEGER NOT NULL DEFAULT 0;
-- Stage names outside the allowed alphabet so swapped legacy names migrate too.
UPDATE characters SET username='#'||id;
UPDATE characters SET owner=id,slot=1,username=coalesce(nullif((SELECT json_extract(data,'$.name') FROM player_data WHERE account_id=characters.id),''),(SELECT username FROM accounts WHERE id=characters.id));
CREATE UNIQUE INDEX character_slot ON characters(owner,slot);
ALTER TABLE warehouse RENAME TO old_warehouse;
CREATE TABLE warehouse(account_id INTEGER PRIMARY KEY REFERENCES accounts(id),capacity INTEGER NOT NULL,gold INTEGER NOT NULL CHECK(gold>=0),slots TEXT NOT NULL,revision INTEGER NOT NULL);
INSERT INTO warehouse SELECT * FROM old_warehouse;
DROP TABLE old_warehouse;`

type Character struct {
	Created    int64  `json:"-"`
	ID         int64  `json:"id"`
	Slot       int    `json:"slot"`
	Name       string `json:"name"`
	Class      int    `json:"class"`
	DeleteAt   int64  `json:"deleteAt"`
	Level      int    `json:"level"`
	Rebirth    int    `json:"rebirth"`
	Power      int    `json:"power"`
	LastPlayed int64  `json:"lastPlayed"`
}

var characterName = regexp.MustCompile(`^[\p{Han}a-zA-Z0-9_]{2,16}$`)
var ErrCharacter = errors.New("角色不可用")

// Expiry permanently retires the identity. Never recycle names or IDs into
// stale offline social references. NULL slots do not count toward the cap.
func (s *SQLiteStore) Characters(owner int64, action string, c Character, now time.Time, grace time.Duration) ([]Character, error) {
	tx, err := s.db.Begin()
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	if _, err = tx.Exec(`UPDATE characters SET slot=NULL WHERE owner=? AND slot IS NOT NULL AND delete_at BETWEEN 1 AND ?`, owner, now.Unix()); err != nil {
		return nil, err
	}
	switch action {
	case "list":
	case "create":
		if !characterName.MatchString(c.Name) || c.Slot < 1 || c.Slot > 4 || c.Class < 1 {
			return nil, ErrCharacter
		}
		res, err := tx.Exec(`INSERT INTO characters(id,owner,slot,username,class_id) SELECT max(coalesce((SELECT max(id) FROM accounts),0),coalesce(max(id),0))+1,?,?,?,? FROM characters WHERE true ON CONFLICT DO NOTHING`, owner, c.Slot, c.Name, c.Class)
		if err != nil {
			return nil, err
		}
		if n, _ := res.RowsAffected(); n != 1 {
			return nil, ErrExists
		}
	case "delete", "restore":
		deadline := int64(0)
		if action == "delete" {
			deadline = now.Add(grace).Unix()
		}
		res, err := tx.Exec(`UPDATE characters SET delete_at=? WHERE owner=? AND id=? AND slot IS NOT NULL AND
 ((?=0 AND delete_at>?) OR (?>0 AND delete_at=0
 AND NOT EXISTS(SELECT 1 FROM guild_members WHERE account_id=characters.id)
 AND NOT EXISTS(SELECT 1 FROM market WHERE seller=characters.id OR bidder=characters.id)
 AND NOT EXISTS(SELECT 1 FROM marriage WHERE id=characters.id AND spouse IS NOT NULL)
 AND NOT EXISTS(SELECT 1 FROM mentorship WHERE json_extract(data,'$.Teacher')=characters.id
 OR (account_id=characters.id AND json_extract(data,'$.Teacher')>0))))`, deadline, owner, c.ID, deadline, now.Unix(), deadline)
		if err != nil {
			return nil, err
		}
		if n, _ := res.RowsAffected(); n != 1 {
			return nil, ErrCharacter
		}
	default:
		return nil, ErrCharacter
	}
	rows, err := tx.Query(`SELECT id,slot,username,class_id,delete_at FROM characters WHERE owner=? AND slot IS NOT NULL ORDER BY slot`, owner)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []Character{}
	for rows.Next() {
		var row Character
		if err = rows.Scan(&row.ID, &row.Slot, &row.Name, &row.Class, &row.DeleteAt); err != nil {
			return nil, err
		}
		out = append(out, row)
	}
	if err = rows.Err(); err != nil {
		return nil, err
	}
	return out, tx.Commit()
}
func (s *SQLiteStore) SelectCharacter(owner, id int64) (Character, error) {
	var c Character
	err := s.db.QueryRow(`SELECT id,slot,username,class_id,coalesce(nullif(seven_start,0),unixepoch(created_at),0) FROM characters WHERE owner=? AND id=? AND slot IS NOT NULL AND delete_at=0`, owner, id).Scan(&c.ID, &c.Slot, &c.Name, &c.Class, &c.Created)
	return c, err
}
