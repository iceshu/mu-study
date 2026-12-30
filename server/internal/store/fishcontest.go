package store

import (
	"context"
	"database/sql"
	"errors"
)

type FishPlace struct {
	ID    int64  `json:"-"`
	Rank  int    `json:"rank"`
	Name  string `json:"name"`
	Grams int    `json:"grams"`
}

// Same ranking for display and payout, including the character-ID tie break.
const fishQuery = `WITH board AS (
 SELECT c.id,c.username,f.grams,row_number() OVER (ORDER BY f.grams DESC,c.id) AS place
 FROM fish_contest f JOIN characters c ON c.id=f.id
 WHERE f.ends=? AND c.slot IS NOT NULL AND c.delete_at=0)
 SELECT id,username,grams,place FROM board WHERE place<=3 OR id=? ORDER BY place`

func fishRows(rows *sql.Rows, err error) ([]FishPlace, error) {
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []FishPlace
	for rows.Next() {
		var p FishPlace
		if err := rows.Scan(&p.ID, &p.Name, &p.Grams, &p.Rank); err != nil {
			return nil, err
		}
		out = append(out, p)
	}
	return out, rows.Err()
}
func (s *SQLiteStore) FishPlaces(end, me int64) ([]FishPlace, error) {
	return fishRows(s.db.Query(fishQuery, end, me))
}

func (s *SQLiteStore) SettleFish(through int64, awards func(int64, FishPlace) MailDraft) ([]Mail, error) {
	tx, err := s.db.Begin()
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	if _, err = tx.Exec(`INSERT INTO fish_clock VALUES(1,?) ON CONFLICT(singleton) DO UPDATE SET through=max(through,excluded.through)`, through); err != nil {
		return nil, err
	}
	var st Settlement
	for {
		var end int64
		err = tx.QueryRow(`SELECT ends FROM fish_contest WHERE ends<=? ORDER BY ends LIMIT 1`, through).Scan(&end)
		if errors.Is(err, sql.ErrNoRows) {
			break
		}
		if err != nil {
			return nil, err
		}
		places, err := fishRows(tx.Query(fishQuery, end, 0))
		if err != nil {
			return nil, err
		}
		for _, p := range places {
			st.Mail = append(st.Mail, awards(end, p))
		}
		if _, err = tx.Exec(`DELETE FROM fish_contest WHERE ends=?`, end); err != nil {
			return nil, err
		}
	}
	return commitMarket(context.Background(), tx, st)
}
