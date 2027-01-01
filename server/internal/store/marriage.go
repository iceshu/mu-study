package store

import (
	"context"
	"encoding/json"
)

type Marriage struct {
	IntimacyBase, IntimacyPaid        int
	Partner                           int64
	Name, Title                       string
	Since, NextJump, Remarry, Claimed int64
}

func (s *SQLiteStore) Marriages() (map[int64]Marriage, error) {
	rows, err := s.db.Query(`SELECT id,data FROM marriage`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := map[int64]Marriage{}
	for rows.Next() {
		var id int64
		var raw []byte
		var m Marriage
		if err = rows.Scan(&id, &raw); err != nil {
			return nil, err
		}
		if err = json.Unmarshal(raw, &m); err != nil {
			return nil, err
		}
		out[id] = m
	}
	return out, rows.Err()
}

// Both relationship rows and the acting character's wallet commit together.
func (s *SQLiteStore) SaveMarriage(p PlayerData, changes map[int64]Marriage) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	for id, m := range changes {
		raw, err := json.Marshal(m)
		if err != nil {
			return err
		}
		if _, err = tx.Exec(`INSERT INTO marriage VALUES(?,nullif(?,0),?) ON CONFLICT(id) DO UPDATE SET spouse=excluded.spouse,data=excluded.data`, id, m.Partner, string(raw)); err != nil {
			return err
		}
	}
	if err = savePlayerTx(context.Background(), tx, p); err != nil {
		return err
	}
	return tx.Commit()
}
