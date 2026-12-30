package store

import (
	"database/sql"
	"encoding/json"
	"fmt"
)

// Points are separate from mutable character documents: a defender can be
// online in a different world and autosave without undoing a match.
type ArenaRow struct {
	ID      int64
	Points  int
	Defense PlayerData
}

func (s *SQLiteStore) ArenaSnapshot(p PlayerData, day string) error {
	b, err := json.Marshal(p)
	if err != nil {
		return err
	}
	_, err = s.db.Exec(`INSERT INTO arena(id,defense,joined) VALUES(?,?,?) ON CONFLICT(id) DO UPDATE SET defense=excluded.defense`, p.AccountID, string(b), day)
	return err
}

// ArenaWindow returns the absolute zero-based start and a consistent slice
// centered on id. id=0 reads the first limit rows for the public board.
func (s *SQLiteStore) ArenaWindow(id int64, limit int) (int, []ArenaRow, error) {
	tx, err := s.db.Begin()
	if err != nil {
		return 0, nil, err
	}
	defer tx.Rollback()
	start := 0
	if id != 0 {
		var points, before int
		if err = tx.QueryRow(`SELECT points FROM arena WHERE id=?`, id).Scan(&points); err != nil {
			return 0, nil, err
		}
		if err = tx.QueryRow(`SELECT count(*) FROM arena WHERE points>? OR (points=? AND id<?)`, points, points, id).Scan(&before); err != nil {
			return 0, nil, err
		}
		start = max(0, before-limit)
		limit = before + limit + 1 - start
	}
	rows, err := tx.Query(`SELECT id,points,defense FROM arena ORDER BY points DESC,id LIMIT ? OFFSET ?`, limit, start)
	if err != nil {
		return 0, nil, err
	}
	defer rows.Close()
	var out []ArenaRow
	for rows.Next() {
		var a ArenaRow
		var b string
		if err = rows.Scan(&a.ID, &a.Points, &b); err != nil {
			return 0, nil, err
		}
		if err = json.Unmarshal([]byte(b), &a.Defense); err != nil {
			return 0, nil, err
		}
		out = append(out, a)
	}
	return start, out, rows.Err()
}

func (s *SQLiteStore) ArenaScore(id, other int64, change func(int, int) int, season string, advance func(*LadderProgress), rankSeason bool) (int, error) {
	tx, err := s.db.Begin()
	if err != nil {
		return 0, err
	}
	defer tx.Rollback()
	var a, b int
	if err = tx.QueryRow(`SELECT a.points,b.points FROM arena a,arena b WHERE a.id=? AND b.id=? AND a.id<>b.id`, id, other).Scan(&a, &b); err != nil {
		return 0, err
	}
	d := max(-a, min(b, change(a, b)))
	if _, err = tx.Exec(`UPDATE arena SET points=points+CASE id WHEN ? THEN ? ELSE -? END WHERE id IN (?,?)`, id, d, d, id, other); err != nil {
		return 0, err
	}
	// Only the challenger plays. Store negative net points for ascending
	// ledger order; retain losses even while the player is off the board.
	if rankSeason {
		_, err = tx.Exec(`INSERT INTO weekly_speed(event,week,id,ms)
 SELECT ?,?,?,? WHERE NOT EXISTS(SELECT 1 FROM weekly_speed_clock WHERE event=? AND week>?)
 ON CONFLICT(event,week,id) DO UPDATE SET ms=ms+excluded.ms`, ArenaSeason, season, id, -d, ArenaSeason, season)
		if err != nil {
			return 0, err
		}
	}
	if advance != nil {
		p, err := readLadder(tx, season, id)
		if err != nil {
			return 0, err
		}
		advance(&p)
		data, err := json.Marshal(p)
		if err != nil {
			return 0, err
		}
		if _, err = tx.Exec(`INSERT OR REPLACE INTO ladder(season,id,data) VALUES(?,?,?)`, season, id, string(data)); err != nil {
			return 0, err
		}
	}
	return d, tx.Commit()
}

// Pay a single frozen standing, atomically with its day marker. In particular
// a character climbing into the top tiers later today cannot be paid again.
func (s *SQLiteStore) ArenaRewards(day string, limit int, reward func(int) int) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	res, err := tx.Exec(`INSERT OR IGNORE INTO arena_payout(day) VALUES(?)`, day)
	if err != nil {
		return err
	}
	n, err := res.RowsAffected()
	if err != nil || n == 0 {
		return err
	}
	ids, err := arenaWinners(tx, day, limit)
	if err != nil {
		return err
	}
	for i, id := range ids {
		rank := i + 1
		gold := reward(rank)
		b, err := json.Marshal([]MailAttachment{{Gold: gold}})
		if err != nil {
			return err
		}
		if _, err = tx.Exec(`INSERT INTO mails(account_id,sender,title,body,attachments) VALUES(?,?,?,?,?)`, id, "竞技场", "竞技场每日奖励", fmt.Sprintf("昨日排名第 %d 名，奖励 %d 金币", rank, gold), string(b)); err != nil {
			return err
		}
	}
	return tx.Commit()
}

func arenaWinners(tx *sql.Tx, day string, limit int) ([]int64, error) {
	rows, err := tx.Query(`SELECT id FROM arena WHERE joined<? ORDER BY points DESC,id LIMIT ?`, day, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var ids []int64
	for rows.Next() {
		var id int64
		if err = rows.Scan(&id); err != nil {
			return nil, err
		}
		ids = append(ids, id)
	}
	return ids, rows.Err()
}
