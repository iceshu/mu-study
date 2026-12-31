package store

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
)

type FashionEntry struct {
	Serial  int64  `json:"entry"`
	Name    string `json:"name"`
	Costume int    `json:"costume"`
	Votes   int    `json:"votes"`
	Mine    bool   `json:"mine"`
}

type FashionBoard struct {
	Rows    []FashionEntry `json:"rows"`
	Entered int            `json:"entered"`
	Voted   int64          `json:"voted"`
	Page    int            `json:"page"`
	More    bool           `json:"more"`
}

// The serial is a public, never-reused entry token, not a character ID.
const fashionRank = ` FROM fashion_entries e JOIN characters c ON c.id=e.id
 LEFT JOIN fashion_votes v ON v.entry=e.serial
 WHERE e.week=? AND c.slot IS NOT NULL AND c.delete_at=0
 GROUP BY e.serial ORDER BY count(v.entry) DESC,e.serial ASC LIMIT ? OFFSET ?`

const FashionPage = 10

// Apply at most one action and return a consistent board snapshot. The clock
// rejects late writes from world queues after a week has already been paid.
func (s *SQLiteStore) Fashion(week, month string, id int64, costume int, vote int64, page int) (FashionBoard, error) {
	b := FashionBoard{Page: page, Rows: []FashionEntry{}}
	tx, err := s.db.Begin()
	if err != nil {
		return b, err
	}
	defer tx.Rollback()
	if costume > 0 {
		_, err = tx.Exec(`INSERT INTO fashion_entries(week,id,costume) SELECT ?,?,? WHERE NOT EXISTS(SELECT 1 FROM fashion_clock WHERE week>?) ON CONFLICT(week,id) DO NOTHING`, week, id, costume, week)
	} else if vote > 0 {
		// Only a newly accepted ballot credits the recipient. The month is
		// determined at vote time, not by the Monday of the show.
		var recipient int64
		err = tx.QueryRow(`INSERT INTO fashion_votes SELECT e.week,?,e.serial
			FROM fashion_entries e JOIN characters c ON c.id=e.id
			WHERE e.week=? AND e.serial=? AND e.id<>? AND c.slot IS NOT NULL AND c.delete_at=0
			ON CONFLICT(week,voter) DO NOTHING
			RETURNING (SELECT id FROM fashion_entries WHERE serial=?)`, id, week, vote, id, vote).Scan(&recipient)
		if errors.Is(err, sql.ErrNoRows) {
			err = nil
		} else if err == nil && month != "" {
			err = addSeasonTotalTx(tx, FashionSeason, month, recipient, 1)
		}
	}
	if err != nil {
		return b, err
	}
	err = tx.QueryRow(`SELECT coalesce((SELECT costume FROM fashion_entries WHERE week=? AND id=?),0),coalesce((SELECT entry FROM fashion_votes WHERE week=? AND voter=?),0)`, week, id, week, id).Scan(&b.Entered, &b.Voted)
	if err != nil {
		return b, err
	}
	rows, err := tx.Query(`SELECT e.serial,c.username,e.costume,count(v.entry),e.id=?`+fashionRank, id, week, FashionPage+1, page*FashionPage)
	if err != nil {
		return b, err
	}
	defer rows.Close()
	for rows.Next() {
		var r FashionEntry
		if err = rows.Scan(&r.Serial, &r.Name, &r.Costume, &r.Votes, &r.Mine); err != nil {
			return b, err
		}
		b.Rows = append(b.Rows, r)
	}
	if err = rows.Err(); err != nil {
		return b, err
	}
	if len(b.Rows) > FashionPage {
		b.More = true
		b.Rows = b.Rows[:FashionPage]
	}
	return b, tx.Commit()
}

func (s *SQLiteStore) SettleFashion(current string, gold []int) ([]Mail, error) {
	tx, err := s.db.Begin()
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	_, err = tx.Exec(`INSERT INTO fashion_clock VALUES(1,?) ON CONFLICT(singleton) DO UPDATE SET week=excluded.week WHERE week<excluded.week`, current)
	if err != nil {
		return nil, err
	}
	var st Settlement
	for {
		var week string
		err = tx.QueryRow(`SELECT week FROM fashion_entries WHERE week<? ORDER BY week LIMIT 1`, current).Scan(&week)
		if errors.Is(err, sql.ErrNoRows) {
			break
		}
		if err != nil {
			return nil, err
		}
		rows, err := tx.Query(`SELECT e.id,count(v.entry)`+fashionRank, week, len(gold), 0)
		if err != nil {
			return nil, err
		}
		rank := 0
		for rows.Next() {
			var id int64
			var votes int
			if err = rows.Scan(&id, &votes); err != nil {
				rows.Close()
				return nil, err
			}
			if votes > 0 {
				st.Mail = append(st.Mail, MailDraft{AccountID: id, Title: fmt.Sprintf("时装秀 · 第%d名", rank+1), Body: fmt.Sprintf("%s 周赛获得 %d 票，请查收奖励。", week, votes), Attachments: []MailAttachment{{Gold: gold[rank]}}})
				rank++
			}
		}
		if err = rows.Err(); err != nil {
			return nil, err
		}
		if _, err = tx.Exec(`DELETE FROM fashion_entries WHERE week=?`, week); err != nil {
			return nil, err
		}
		if _, err = tx.Exec(`DELETE FROM fashion_votes WHERE week=?`, week); err != nil {
			return nil, err
		}
	}
	return commitMarket(context.Background(), tx, st)
}
