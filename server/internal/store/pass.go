package store

import "encoding/json"

type PassProgress struct {
	Season      int    `json:"season"`
	XP          int    `json:"xp"`
	Elite       bool   `json:"elite"`
	FreeClaims  uint32 `json:"freeClaims"`
	EliteClaims uint32 `json:"eliteClaims"`
	EventDay    string `json:"eventDay"`
}

// Read only expired passes. Never rewrite offline player snapshots: a login or
// map transfer may have acquired the character while the sweep was running.
func (s *SQLiteStore) ExpiredPasses(season int) (map[int64]PassProgress, error) {
	rows, err := s.db.Query(`SELECT p.account_id,json_extract(data,'$.pass') FROM player_data p JOIN characters c ON c.id=p.account_id
 WHERE c.slot IS NOT NULL AND json_extract(data,'$.pass.elite')=1 AND json_extract(data,'$.pass.season')<?
 AND NOT EXISTS(SELECT 1 FROM pass_mail m WHERE m.account_id=p.account_id AND m.season=json_extract(data,'$.pass.season'))`, season)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make(map[int64]PassProgress)
	for rows.Next() {
		var id int64
		var b string
		var p PassProgress
		if err := rows.Scan(&id, &b); err != nil {
			return nil, err
		}
		if err := json.Unmarshal([]byte(b), &p); err != nil {
			return nil, err
		}
		out[id] = p
	}
	return out, rows.Err()
}

// The receipt survives mail claims, retries, restarts and concurrent logins.
func (s *SQLiteStore) SettlePass(season int, d MailDraft) (int64, error) {
	b, err := json.Marshal(d.Attachments)
	if err != nil {
		return 0, err
	}
	tx, err := s.db.Begin()
	if err != nil {
		return 0, err
	}
	defer tx.Rollback()
	r, err := tx.Exec(`INSERT INTO pass_mail VALUES(?,?) ON CONFLICT DO NOTHING`, d.AccountID, season)
	if err != nil {
		return 0, err
	}
	n, err := r.RowsAffected()
	if err != nil || n == 0 {
		return 0, err
	}
	var id int64
	if len(d.Attachments) > 0 {
		r, err = tx.Exec(`INSERT INTO mails(account_id,sender,title,body,attachments) VALUES(?,?,?,?,?)`, d.AccountID, d.Sender, d.Title, d.Body, string(b))
		if err != nil {
			return 0, err
		}
		id, err = r.LastInsertId()
		if err != nil {
			return 0, err
		}
	}
	return id, tx.Commit()
}
