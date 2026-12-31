package store

import "encoding/json"

func (s *SQLiteStore) RaidLocked(id int64, week string) (bool, error) {
	var locked bool
	err := s.db.QueryRow(`SELECT EXISTS(SELECT 1 FROM teamraid_clear WHERE id=? AND week>=?)`, id, week).Scan(&locked)
	return locked, err
}

// One high-water mark per character. Deleting a claimed mail cannot reset it.
func (s *SQLiteStore) RaidLoot(week, month string, m MailDraft) (int64, error) {
	raw, err := json.Marshal(m.Attachments)
	if err != nil {
		return 0, err
	}
	tx, err := s.db.Begin()
	if err != nil {
		return 0, err
	}
	defer tx.Rollback()
	r, err := tx.Exec(`INSERT INTO teamraid_clear(id,week) VALUES(?,?) ON CONFLICT(id) DO UPDATE SET week=excluded.week WHERE week<excluded.week`, m.AccountID, week)
	if err != nil {
		return 0, err
	}
	if n, err := r.RowsAffected(); err != nil || n == 0 {
		return 0, err
	}
	if month != "" {
		if err := addSeasonTotalTx(tx, RaidSeason, month, m.AccountID, 1); err != nil {
			return 0, err
		}
	}
	var id int64
	err = tx.QueryRow(`INSERT INTO mails(account_id,sender,title,body,attachments) VALUES(?,?,?,?,?) RETURNING id`, m.AccountID, m.Sender, m.Title, m.Body, string(raw)).Scan(&id)
	if err != nil {
		return 0, err
	}
	return id, tx.Commit()
}
