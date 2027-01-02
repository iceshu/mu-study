package store

import (
	"context"
	"fmt"
)

// Revision covers both the offered lineup and the result, even across reconnects.
type TrioRecord struct {
	Revision int    `json:"revision"`
	Day      string `json:"-"`
	Used     int    `json:"used"`
	Points   int    `json:"points"`
	Peak     int    `json:"peak"`
	Draft    string `json:"-"`
}

func (s *SQLiteStore) Trio(month string, id int64) (TrioRecord, error) {
	var p TrioRecord
	if _, err := s.db.Exec(`INSERT OR IGNORE INTO arena_trio(month,id,revision,day,used,points,peak,draft) VALUES(?,?,0,'',0,0,0,'')`, month, id); err != nil {
		return p, err
	}
	err := s.db.QueryRow(`SELECT revision,day,used,points,peak,draft FROM arena_trio WHERE month=? AND id=? AND paid=0`, month, id).Scan(&p.Revision, &p.Day, &p.Used, &p.Points, &p.Peak, &p.Draft)
	return p, err
}

func (s *SQLiteStore) SaveTrio(month string, id int64, p TrioRecord) error {
	res, err := s.db.Exec(`UPDATE arena_trio SET revision=revision+1,day=?,used=?,points=?,peak=?,draft=? WHERE month=? AND id=? AND revision=? AND paid=0`, p.Day, p.Used, p.Points, p.Peak, p.Draft, month, id, p.Revision)
	if err != nil {
		return err
	}
	n, err := res.RowsAffected()
	if err != nil {
		return err
	}
	if n != 1 {
		return fmt.Errorf("expired trio draft")
	}
	return nil
}

// Settle one bounded batch per rank tick. A failed mail rolls back its marker.
func (s *SQLiteStore) SettleTrio(month string, reward func(int) (string, int)) ([]Mail, error) {
	tx, err := s.db.Begin()
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	rows, err := tx.Query(`UPDATE arena_trio SET paid=1,draft='' WHERE rowid IN (SELECT rowid FROM arena_trio WHERE month<? AND paid=0 LIMIT 500) RETURNING id,month,peak`, month)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	type winner struct {
		id    int64
		month string
		peak  int
	}
	var st Settlement
	for rows.Next() {
		var w winner
		if err := rows.Scan(&w.id, &w.month, &w.peak); err != nil {
			return nil, err
		}
		tier, gold := reward(w.peak)
		if gold == 0 {
			continue
		}
		st.Mail = append(st.Mail, MailDraft{AccountID: w.id, Title: "三人战队 · " + tier,
			Body: fmt.Sprintf("%s 赛季最高 %d 分，段位奖励 %d 金币。", w.month, w.peak, gold), Attachments: []MailAttachment{{Gold: gold}}})
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	return commitMarket(context.Background(), tx, st)
}
