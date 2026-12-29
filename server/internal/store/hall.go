package store

import (
	"database/sql"
	"encoding/json"
)

// Keep arena points/id ordering, excluding deleted characters and stale defenses.
func (s *SQLiteStore) HallArena() (ArenaRow, error) {
	var a ArenaRow
	err := s.db.QueryRow(`SELECT a.id,a.points,c.username FROM arena a JOIN characters c ON c.id=a.id
 WHERE c.slot IS NOT NULL AND c.delete_at=0 ORDER BY a.points DESC,a.id LIMIT 1`).Scan(&a.ID, &a.Points, &a.Defense.Name)
	if err == sql.ErrNoRows {
		err = nil
	}
	return a, err
}

func (s *SQLiteStore) HallGuild() (Guild, error) {
	var g Guild
	err := s.db.QueryRow(`SELECT name,leader_account_id,exp FROM guilds ORDER BY exp DESC,id LIMIT 1`).Scan(&g.Name, &g.LeaderAccountID, &g.Exp)
	if err == sql.ErrNoRows {
		err = nil
	}
	return g, err
}

func (s *SQLiteStore) HallHistory(limit int) ([][]byte, error) {
	rows, err := s.db.Query(`SELECT snapshot FROM hall_weeks ORDER BY week DESC LIMIT ?`, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out [][]byte
	for rows.Next() {
		var raw []byte
		if err := rows.Scan(&raw); err != nil {
			return nil, err
		}
		out = append(out, raw)
	}
	return out, rows.Err()
}

// The Monday key and all offline grants commit together, even across restarts.
func (s *SQLiteStore) SettleHall(week string, snapshot []byte, mails []MailDraft) (bool, error) {
	tx, err := s.db.Begin()
	if err != nil {
		return false, err
	}
	defer tx.Rollback()
	res, err := tx.Exec(`INSERT INTO hall_weeks VALUES(?,?) ON CONFLICT(week) DO NOTHING`, week, string(snapshot))
	if err != nil {
		return false, err
	}
	if n, err := res.RowsAffected(); err != nil || n == 0 {
		return false, err
	}
	for _, m := range mails {
		raw, err := json.Marshal(m.Attachments)
		if err != nil {
			return false, err
		}
		if _, err = tx.Exec(`INSERT INTO mails(account_id,sender,title,body,attachments) VALUES(?,?,?,?,?)`, m.AccountID, m.Sender, m.Title, m.Body, string(raw)); err != nil {
			return false, err
		}
	}
	if err := tx.Commit(); err != nil {
		return false, err
	}
	return true, nil
}
