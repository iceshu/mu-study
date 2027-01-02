package store

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
)

const FiveStake = 1000
const FiveDaily = 5

type FiveRank struct {
	Name   string `json:"name"`
	Points int    `json:"points"`
	Wins   int    `json:"wins"`
	Title  string `json:"title"`
}

func (r *FiveRank) award() {
	switch {
	case r.Wins >= 30:
		r.Title = "五军战神"
	case r.Wins >= 10:
		r.Title = "破阵统帅"
	case r.Wins >= 1:
		r.Title = "先锋骑士"
	default:
		r.Title = "未封号"
	}
}

func (s *SQLiteStore) FiveTitles(month string) (map[int64]string, error) {
	rows, err := s.db.Query(`SELECT captain,count(*) FROM arena_five WHERE month=? AND settled AND winner=1 GROUP BY captain`, month)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := map[int64]string{}
	for rows.Next() {
		var id int64
		var r FiveRank
		if err = rows.Scan(&id, &r.Wins); err != nil {
			return nil, err
		}
		r.award()
		out[id] = r.Title
	}
	return out, rows.Err()
}

type FiveMatch struct {
	ID      int64           `json:"id"`
	Name    string          `json:"name"`
	Mine    bool            `json:"mine"`
	Seconds int             `json:"seconds"`
	Ticket  int             `json:"ticket"`
	Winner  int             `json:"winner"`
	Delta   int             `json:"delta"`
	Battle  json.RawMessage `json:"battle,omitempty"`
}
type FiveBoard struct {
	FiveRank
	Previous string      `json:"previous"`
	Used     int         `json:"used"`
	Revision int         `json:"revision"`
	Top      []FiveRank  `json:"top"`
	Matches  []FiveMatch `json:"matches"`
}

// The result stays private until settlement; expose only the frozen lineup before lock.
func (s *SQLiteStore) FiveBoard(id int64, month, prev, day string, now int64) (b FiveBoard, err error) {
	tx, err := s.db.Begin()
	if err != nil {
		return b, err
	}
	defer tx.Rollback()
	b.Top = []FiveRank{}
	b.Matches = []FiveMatch{}
	err = tx.QueryRow(`SELECT coalesce(max(id),0),count(*) FILTER(WHERE day=?),coalesce(sum(delta) FILTER(WHERE settled),0),count(*) FILTER(WHERE settled AND winner=1) FROM arena_five WHERE month=? AND captain=?`, day, month, id).Scan(&b.Revision, &b.Used, &b.Points, &b.Wins)
	if err != nil {
		return b, err
	}
	b.award()
	var last FiveRank
	if err = tx.QueryRow(`SELECT count(*) FROM arena_five WHERE month=? AND captain=? AND settled AND winner=1`, prev, id).Scan(&last.Wins); err != nil {
		return b, err
	}
	last.award()
	b.Previous = last.Title
	rows, err := tx.Query(`SELECT name,sum(delta),count(*) FILTER(WHERE winner=1) FROM arena_five WHERE month=? AND settled GROUP BY captain ORDER BY sum(delta) DESC,captain LIMIT 5`, month)
	if err != nil {
		return b, err
	}
	for rows.Next() {
		var r FiveRank
		if err = rows.Scan(&r.Name, &r.Points, &r.Wins); err != nil {
			rows.Close()
			return b, err
		}
		r.award()
		b.Top = append(b.Top, r)
	}
	rows.Close()
	if err = rows.Err(); err != nil {
		return b, err
	}
	rows, err = tx.Query(`SELECT id,name,captain=?,close_at,coalesce(side,0),CASE WHEN settled THEN winner ELSE 0 END,CASE WHEN settled THEN delta ELSE 0 END,CASE WHEN settled THEN battle ELSE json_object('units',json_extract(battle,'$.units')) END FROM arena_five LEFT JOIN five_ticket ON match=id AND spectator=? WHERE NOT settled OR captain=? OR side IS NOT NULL OR close_at>? ORDER BY settled, (captain=? OR side IS NOT NULL) DESC,id DESC LIMIT 20`, id, id, id, now-120, id)
	if err != nil {
		return b, err
	}
	defer rows.Close()
	for rows.Next() {
		var m FiveMatch
		var closeAt int64
		var raw string
		if err = rows.Scan(&m.ID, &m.Name, &m.Mine, &closeAt, &m.Ticket, &m.Winner, &m.Delta, &raw); err != nil {
			return b, err
		}
		m.Seconds = max(0, int(closeAt-now))
		m.Battle = json.RawMessage(raw)
		b.Matches = append(b.Matches, m)
	}
	return b, rows.Err()
}

func (s *SQLiteStore) StartFive(id int64, name, month, day string, revision, delta, winner int, closeAt int64, battle []byte) error {
	res, err := s.db.Exec(`INSERT INTO arena_five(captain,name,month,day,delta,winner,close_at,battle) SELECT ?,?,?,?,?,?,?,? WHERE NOT EXISTS(SELECT 1 FROM arena_five WHERE captain=? AND NOT settled) AND (SELECT coalesce(max(id),0) FROM arena_five WHERE captain=? AND month=?)=? AND (SELECT count(*) FROM arena_five WHERE captain=? AND month=? AND day=?)<?`, id, name, month, day, delta, winner, closeAt, string(battle), id, id, month, revision, id, month, day, FiveDaily)
	if err != nil {
		return err
	}
	if n, _ := res.RowsAffected(); n != 1 {
		return errors.New("five match unavailable")
	}
	return nil
}

// Save the debit and unique ticket together, or neither.
func (s *SQLiteStore) BetFive(p PlayerData, match int64, side int, now int64) error {
	if p.Gold < FiveStake || (side != 1 && side != 2) {
		return errors.New("invalid ticket")
	}
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	res, err := tx.Exec(`INSERT INTO five_ticket SELECT id,?,?,? FROM arena_five WHERE id=? AND captain<>? AND close_at>? AND NOT settled`, p.AccountID, side, FiveStake, match, p.AccountID, now)
	if err != nil {
		return err
	}
	if n, _ := res.RowsAffected(); n != 1 {
		return errors.New("ticket unavailable")
	}
	p.Gold -= FiveStake
	if err = savePlayerTx(context.Background(), tx, p); err != nil {
		return err
	}
	return tx.Commit()
}

func (s *SQLiteStore) SettleFive(now int64) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	rows, err := tx.Query(`SELECT spectator,match,stake FROM five_ticket JOIN arena_five ON match=id WHERE NOT settled AND close_at<=? AND side=winner`, now)
	if err != nil {
		return err
	}
	type prize struct {
		id, match int64
		stake     int
	}
	var wins []prize
	for rows.Next() {
		var v prize
		if err = rows.Scan(&v.id, &v.match, &v.stake); err != nil {
			rows.Close()
			return err
		}
		wins = append(wins, v)
	}
	rows.Close()
	if err = rows.Err(); err != nil {
		return err
	}
	for _, v := range wins {
		a, _ := json.Marshal([]MailAttachment{{Gold: v.stake * 2}})
		if _, err = tx.Exec(`INSERT INTO mails(account_id,sender,title,body,attachments) VALUES(?,?,?,?,?)`, v.id, "竞技场", "五军竞猜命中", fmt.Sprintf("第 %d 场，含本金双倍返还", v.match), string(a)); err != nil {
			return err
		}
	}
	if _, err = tx.Exec(`UPDATE arena_five SET settled=1 WHERE NOT settled AND close_at<=?`, now); err != nil {
		return err
	}
	return tx.Commit()
}
