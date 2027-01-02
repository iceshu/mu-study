package store

import (
	"encoding/json"
)

// MentorRecord belongs to an account, not a particular pairing. Paid milestones
// and credited levels survive dissolution and rebirth.
type MentorRecord struct {
	ID, Teacher, Until                  int64
	Name, Title, Day                    string
	Level, High, Activity, Points, Paid int
	ShopSerial                          int64
	Graduates, GiftsClaimed             int
}

func (s *SQLiteStore) Mentors() (map[int64]MentorRecord, error) {
	rows, err := s.db.Query(`SELECT data FROM mentorship`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := map[int64]MentorRecord{}
	for rows.Next() {
		var raw string
		var m MentorRecord
		if err = rows.Scan(&raw); err != nil {
			return nil, err
		}
		if err = json.Unmarshal([]byte(raw), &m); err != nil {
			return nil, err
		}
		out[m.ID] = m
	}
	return out, rows.Err()
}

// Commit progress or exchange receipts and inboxes atomically, even for offline players.
func (s *SQLiteStore) SaveMentors(records []MentorRecord, mails []MailDraft) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	for _, m := range records {
		raw, err := json.Marshal(m)
		if err != nil {
			return err
		}
		if _, err = tx.Exec(`INSERT INTO mentorship VALUES(?,?) ON CONFLICT(account_id) DO UPDATE SET data=excluded.data`, m.ID, string(raw)); err != nil {
			return err
		}
	}
	for _, m := range mails {
		raw, err := json.Marshal(m.Attachments)
		if err != nil {
			return err
		}
		if _, err = tx.Exec(`INSERT INTO mails(account_id,sender,title,body,attachments) VALUES(?,?,?,?,?)`, m.AccountID, "师徒堂", m.Title, m.Body, string(raw)); err != nil {
			return err
		}
	}
	return tx.Commit()
}
