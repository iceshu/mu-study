package store

import (
	"database/sql"
	"encoding/json"
)

func (s *SQLiteStore) LastBossContest(boss string) (int64, []byte, error) {
	var opening int64
	var result []byte
	err := s.db.QueryRow(`SELECT opening,result FROM boss_contests WHERE boss=? ORDER BY opening DESC LIMIT 1`, boss).Scan(&opening, &result)
	if err == sql.ErrNoRows {
		err = nil
	}
	return opening, result, err
}

// One calendar opening owns both the final scoreboard and all offline grants.
func (s *SQLiteStore) SettleBossContest(boss string, opening int64, result []byte, mails []MailDraft) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	res, err := tx.Exec(`INSERT INTO boss_contests VALUES(?,?,?) ON CONFLICT DO NOTHING`, boss, opening, string(result))
	if err != nil {
		return err
	}
	if n, err := res.RowsAffected(); err != nil || n == 0 {
		return err
	}
	for _, m := range mails {
		raw, err := json.Marshal(m.Attachments)
		if err != nil {
			return err
		}
		if _, err = tx.Exec(`INSERT INTO mails(account_id,sender,title,body,attachments) VALUES(?,?,?,?,?)`, m.AccountID, m.Sender, m.Title, m.Body, string(raw)); err != nil {
			return err
		}
	}
	return tx.Commit()
}
