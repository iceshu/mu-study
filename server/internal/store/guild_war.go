package store

import (
	"database/sql"
	"encoding/json"
	"fmt"
)

type CastleLord struct {
	Rate int    `json:"rate"`
	Day  string `json:"day"`
	ID   int64  `json:"id"`
	Name string `json:"name"`
}

func (s *SQLiteStore) LastLord() (CastleLord, error) {
	var l CastleLord
	err := s.db.QueryRow(`SELECT day,guild_id,name,coalesce(rate,0) FROM castle_lords LEFT JOIN castle_tax USING(day) ORDER BY day DESC LIMIT 1`).Scan(&l.Day, &l.ID, &l.Name, &l.Rate)
	if err == sql.ErrNoRows {
		err = nil
	}
	return l, err
}

// Check both the current reign and leader in the write itself.
func (s *SQLiteStore) SetCastleTax(l CastleLord, account int64, rate int) error {
	res, err := s.db.Exec(`INSERT INTO castle_tax(day,rate) SELECT day,? FROM castle_lords c JOIN guilds g ON g.id=c.guild_id WHERE c.day=(SELECT max(day) FROM castle_lords) AND c.day=? AND g.id=? AND g.leader_account_id=? ON CONFLICT(day) DO UPDATE SET rate=excluded.rate`, rate, l.Day, l.ID, account)
	if err != nil {
		return err
	}
	n, err := res.RowsAffected()
	if err != nil {
		return err
	}
	if n != 1 {
		return fmt.Errorf("仅现任城主盟主可调税")
	}
	return nil
}

// Day is the Shanghai calendar date. Crown and offline mail commit together;
// a duplicate settlement cannot issue a second pool, even after a restart.
func (s *SQLiteStore) Crown(l CastleLord, pool int) error {
	return s.CrownWithMVP(l, pool, 0, 0)
}

// CrownWithMVP includes the personal award in the same daily idempotency boundary.
func (s *SQLiteStore) CrownWithMVP(l CastleLord, pool int, mvp int64, bonus int) error {
	return s.settleCastle(l, pool, mvp, bonus, false)
}

func (s *SQLiteStore) CrownSiege(l CastleLord, pool int, mvp int64, bonus int) error {
	return s.settleCastle(l, pool, mvp, bonus, true)
}

func (s *SQLiteStore) settleCastle(l CastleLord, pool int, mvp int64, bonus int, siege bool) error {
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
	if siege {
		// A dissolved incumbent forfeits the levy. Never charge daily wars.
		var incumbent CastleLord
		err = tx.QueryRow(`SELECT g.id,g.name,coalesce(t.rate,0) FROM castle_lords c JOIN guilds g ON g.id=c.guild_id LEFT JOIN castle_tax t ON t.day=c.day WHERE c.day=(SELECT max(day) FROM castle_lords WHERE day<?)`, l.Day).Scan(&incumbent.ID, &incumbent.Name, &incumbent.Rate)
		if err != nil && err != sql.ErrNoRows {
			return err
		}
		if levy := pool * incumbent.Rate / 100; levy > 0 {
			incumbent.Day = l.Day
			if err = castleMail(tx, incumbent, levy, "在任城税"); err != nil {
				return err
			}
			pool -= levy
		}
	}
	if err = castleMail(tx, l, pool, "城主税金"); err != nil {
		return err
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
func castleMail(tx *sql.Tx, l CastleLord, pool int, title string) error {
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
		if _, err = tx.Exec(`INSERT INTO mails(account_id,sender,title,body,attachments) VALUES(?,?,?,?,?)`, id, "罗兰城", title, fmt.Sprintf("%s · %s 战盟分得 %d 金币", l.Day, l.Name, gold), string(raw)); err != nil {
			return err
		}
	}
	return nil
}
