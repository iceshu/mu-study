package store

import (
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
)

type LadderProgress struct {
	Score, Wins, Losses, Peak int
	LastDay, DecayedThrough   int
	Promoting                 bool
}

func readLadder(q interface{ QueryRow(string, ...any) *sql.Row }, season string, id int64) (LadderProgress, error) {
	var p LadderProgress
	var data string
	err := q.QueryRow(`SELECT data FROM ladder WHERE season=? AND id=?`, season, id).Scan(&data)
	if errors.Is(err, sql.ErrNoRows) {
		return p, nil
	}
	if err != nil {
		return p, err
	}
	err = json.Unmarshal([]byte(data), &p)
	return p, err
}
func (s *SQLiteStore) Ladder(season string, id int64) (LadderProgress, error) {
	return readLadder(s.db, season, id)
}

// ProjectLadder serializes info reads with match settlement. Never enroll a viewer.
func (s *SQLiteStore) ProjectLadder(season string, id int64, project func(LadderProgress) LadderProgress) (LadderProgress, error) {
	tx, err := s.db.Begin()
	if err != nil {
		return LadderProgress{}, err
	}
	defer tx.Rollback()
	p, err := readLadder(tx, season, id)
	if err != nil {
		return p, err
	}
	if next := project(p); next != p {
		data, err := json.Marshal(next)
		if err != nil {
			return p, err
		}
		if _, err = tx.Exec(`UPDATE ladder SET data=? WHERE season=? AND id=?`, string(data), season, id); err != nil {
			return p, err
		}
		p = next
	}
	return p, tx.Commit()
}

// Only completed challenges create rows. Removing the old season and mailing
// its participants form one transaction, including for offline characters.
func (s *SQLiteStore) SettleLadder(current string, reward func(int) (string, int)) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	rows, err := tx.Query(`SELECT season,id,data FROM ladder WHERE season<?`, current)
	if err != nil {
		return err
	}
	defer rows.Close()
	for rows.Next() {
		var season, data string
		var id int64
		var p LadderProgress
		if err = rows.Scan(&season, &id, &data); err != nil {
			return err
		}
		if err = json.Unmarshal([]byte(data), &p); err != nil {
			return err
		}
		name, gold := reward(p.Peak)
		b, err := json.Marshal([]MailAttachment{{Gold: gold}})
		if err != nil {
			return err
		}
		if _, err = tx.Exec(`INSERT INTO mails(account_id,sender,title,body,attachments) VALUES(?,?,?,?,?)`, id, "巅峰天梯", season+" 赛季奖励", fmt.Sprintf("最高段位：%s，奖励 %d 金币", name, gold), string(b)); err != nil {
			return err
		}
	}
	if err = rows.Err(); err != nil {
		return err
	}
	if _, err = tx.Exec(`DELETE FROM ladder WHERE season<?`, current); err != nil {
		return err
	}
	return tx.Commit()
}
