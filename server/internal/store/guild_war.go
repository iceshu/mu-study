package store

import (
	"database/sql"
	"encoding/json"
	"fmt"
)

type CastleLord struct {
	Day  string `json:"day"`
	ID   int64  `json:"id"`
	Name string `json:"name"`
}

func (s *SQLiteStore) LastLord() (CastleLord, error) {
	var l CastleLord
	err := s.db.QueryRow(`SELECT day,guild_id,name FROM castle_lords ORDER BY day DESC LIMIT 1`).Scan(&l.Day, &l.ID, &l.Name)
	if err == sql.ErrNoRows {
		err = nil
	}
	return l, err
}

// Day is the Shanghai calendar date. Crown and offline mail commit together;
// a duplicate settlement cannot issue a second pool, even after a restart.
func (s *SQLiteStore) Crown(l CastleLord, pool int) error {
	return s.CrownWithMVP(l, pool, 0, 0)
}

// CrownWithMVP includes the personal award in the same daily idempotency boundary.
func (s *SQLiteStore) CrownWithMVP(l CastleLord, pool int, mvp int64, bonus int) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	res, err := tx.Exec(`INSERT INTO castle_lords VALUES(?,?,?) ON CONFLICT(day) DO NOTHING`, l.Day, l.ID, l.Name)
	if err != nil {
		return err
	}
	if n, err := res.RowsAffected(); err != nil || n == 0 {
		return err
	}
	rows, err := tx.Query(`SELECT account_id FROM guild_members WHERE guild_id=? ORDER BY account_id`, l.ID)
	if err != nil {
		return err
	}
	defer rows.Close()
	var ids []int64
	for rows.Next() {
		var id int64
		if err := rows.Scan(&id); err != nil {
			return err
		}
		ids = append(ids, id)
	}
	if err := rows.Err(); err != nil {
		return err
	}
	if len(ids) == 0 {
		return fmt.Errorf("castle lord has no members")
	}
	for i, id := range ids {
		gold := pool / len(ids)
		if i < pool%len(ids) {
			gold++
		}
		if gold == 0 {
			continue
		}
		raw, err := json.Marshal([]MailAttachment{{Gold: gold}})
		if err != nil {
			return err
		}
		if _, err = tx.Exec(`INSERT INTO mails(account_id,sender,title,body,attachments) VALUES(?,?,?,?,?)`, id, "罗兰城", "城主税金", fmt.Sprintf("%s · %s 战盟分得 %d 金币", l.Day, l.Name, gold), string(raw)); err != nil {
			return err
		}
	}
	if mvp > 0 && bonus > 0 {
		raw, err := json.Marshal([]MailAttachment{{Gold: bonus}})
		if err != nil {
			return err
		}
		if _, err = tx.Exec(`INSERT INTO mails(account_id,sender,title,body,attachments) VALUES(?,?,?,?,?)`, mvp, "罗兰城", "攻城 MVP", fmt.Sprintf("%s · 全场最高战功，奖励 %d 金币", l.Day, bonus), string(raw)); err != nil {
			return err
		}
	}
	return tx.Commit()
}
