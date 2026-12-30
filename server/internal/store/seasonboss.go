package store

import (
	"context"
	"database/sql"
	"errors"
)

type BossPlace struct {
	ID     int64  `json:"-"`
	Name   string `json:"name"`
	Rank   int    `json:"rank"`
	Damage int    `json:"damage"`
	Used   int    `json:"used"`
}

// Both the preview and the payout exclude deleted characters and break ties by ID.
func bossPlaces(tx *sql.Tx, month string, me int64) ([]BossPlace, error) {
	rows, err := tx.Query(`WITH board AS (
 SELECT c.id,c.username,b.damage,b.used,row_number() OVER (ORDER BY b.damage DESC,c.id) AS place
 FROM seasonboss b JOIN characters c ON c.id=b.id
 WHERE b.month=? AND c.slot IS NOT NULL AND c.delete_at=0)
 SELECT id,username,damage,used,place FROM board WHERE place<=3 OR id=? ORDER BY place`, month, me)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []BossPlace
	for rows.Next() {
		var p BossPlace
		if err := rows.Scan(&p.ID, &p.Name, &p.Damage, &p.Used, &p.Rank); err != nil {
			return nil, err
		}
		out = append(out, p)
	}
	return out, rows.Err()
}

// A zero hit is a read. Compare used on both insertion and update, and never
// reopen a settled month even if an old world tick arrives after settlement.
func (s *SQLiteStore) SeasonBoss(month string, id int64, used, hit int) ([]BossPlace, bool, error) {
	tx, err := s.db.Begin()
	if err != nil {
		return nil, false, err
	}
	defer tx.Rollback()
	accepted := false
	if hit > 0 {
		res, err := tx.Exec(`INSERT INTO seasonboss(month,id,used,damage)
 SELECT ?,?,?,? WHERE NOT EXISTS (SELECT 1 FROM seasonboss_clock WHERE month>?)
 AND (?=0 OR EXISTS(SELECT 1 FROM seasonboss WHERE month=? AND id=? AND used=?))
 ON CONFLICT(month,id) DO UPDATE SET used=excluded.used,damage=max(damage,excluded.damage) WHERE used=?`, month, id, used+1, hit, month, used, month, id, used, used)
		if err != nil {
			return nil, false, err
		}
		n, err := res.RowsAffected()
		if err != nil {
			return nil, false, err
		}
		accepted = n == 1
	}
	rows, err := bossPlaces(tx, month, id)
	if err != nil {
		return nil, false, err
	}
	return rows, accepted, tx.Commit()
}

func (s *SQLiteStore) SettleSeasonBoss(current string, award func(string, BossPlace) MailDraft) ([]Mail, error) {
	tx, err := s.db.Begin()
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	if _, err = tx.Exec(`INSERT INTO seasonboss_clock VALUES(1,?) ON CONFLICT(singleton) DO UPDATE SET month=excluded.month WHERE month<excluded.month`, current); err != nil {
		return nil, err
	}
	var st Settlement
	for {
		var month string
		err = tx.QueryRow(`SELECT month FROM seasonboss WHERE month<? ORDER BY month LIMIT 1`, current).Scan(&month)
		if errors.Is(err, sql.ErrNoRows) {
			break
		}
		if err != nil {
			return nil, err
		}
		rows, err := bossPlaces(tx, month, 0)
		if err != nil {
			return nil, err
		}
		for _, p := range rows {
			st.Mail = append(st.Mail, award(month, p))
		}
		if _, err = tx.Exec(`DELETE FROM seasonboss WHERE month=?`, month); err != nil {
			return nil, err
		}
	}
	return commitMarket(context.Background(), tx, st)
}
