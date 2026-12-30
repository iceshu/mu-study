package store

import (
	"context"
	"database/sql"
	"errors"
)

type RushPlace struct {
	ID   int64  `json:"-"`
	Name string `json:"name"`
	Rank int    `json:"rank"`
	MS   int64  `json:"ms"`
}

func (s *SQLiteStore) RecordRush(week string, id, ms int64) error {
	_, err := s.db.Exec(`INSERT INTO bossrush(week,id,ms)
 SELECT ?,?,? WHERE ?>0 AND NOT EXISTS(SELECT 1 FROM bossrush_clock WHERE week>?)
 ON CONFLICT(week,id) DO UPDATE SET ms=excluded.ms WHERE excluded.ms<ms`, week, id, ms, ms, week)
	return err
}

// Preview and settlement use the same deterministic tie breaker.
func rushPlaces(q interface {
	Query(string, ...any) (*sql.Rows, error)
}, week string, me int64) ([]RushPlace, error) {
	rows, err := q.Query(`WITH board AS (
 SELECT c.id,c.username,b.ms,row_number() OVER (ORDER BY b.ms,c.id) AS place
 FROM bossrush b JOIN characters c ON c.id=b.id
 WHERE b.week=? AND c.slot IS NOT NULL AND c.delete_at=0)
 SELECT id,username,ms,place FROM board WHERE place<=3 OR id=? ORDER BY place`, week, me)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []RushPlace
	for rows.Next() {
		var p RushPlace
		if err := rows.Scan(&p.ID, &p.Name, &p.MS, &p.Rank); err != nil {
			return nil, err
		}
		out = append(out, p)
	}
	return out, rows.Err()
}

func (s *SQLiteStore) RushBoard(week string, me int64) ([]RushPlace, error) {
	return rushPlaces(s.db, week, me)
}

func (s *SQLiteStore) SettleRush(current string, award func(string, RushPlace) MailDraft) ([]Mail, error) {
	tx, err := s.db.Begin()
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	// Fence delayed hits from other maps in the same transaction as the mail.
	if _, err = tx.Exec(`INSERT INTO bossrush_clock VALUES(1,?) ON CONFLICT(singleton) DO UPDATE SET week=excluded.week WHERE week<excluded.week`, current); err != nil {
		return nil, err
	}
	var st Settlement
	for {
		var week string
		err = tx.QueryRow(`SELECT week FROM bossrush WHERE week<? ORDER BY week LIMIT 1`, current).Scan(&week)
		if errors.Is(err, sql.ErrNoRows) {
			break
		}
		if err != nil {
			return nil, err
		}
		winners, err := rushPlaces(tx, week, 0)
		if err != nil {
			return nil, err
		}
		for _, p := range winners {
			st.Mail = append(st.Mail, award(week, p))
		}
		if _, err = tx.Exec(`DELETE FROM bossrush WHERE week=?`, week); err != nil {
			return nil, err
		}
	}
	return commitMarket(context.Background(), tx, st)
}
