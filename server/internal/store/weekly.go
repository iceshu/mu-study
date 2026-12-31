package store

import (
	"context"
	"database/sql"
	"errors"
)

// Fish and Ore are totals, Race is a positive minimum and Sprite is net points.
type WeeklyScore struct {
	ID                      int64
	Name                    string
	Fish, Ore, Race, Sprite int
}

// Invert grams for the minimum-score ledger; fishing.yaml caps weight at 1,000,000 g.
const FishScoreBase = 1000001

// Negative totals sort highest first. Never reopen a paid month.
func addSeasonTotalTx(tx *sql.Tx, season SpeedEvent, month string, id int64, total int) error {
	_, err := tx.Exec(`INSERT INTO weekly_speed(event,week,id,ms)
		SELECT ?,?,?,? WHERE NOT EXISTS(SELECT 1 FROM weekly_speed_clock WHERE event=? AND week>?)
		ON CONFLICT(event,week,id) DO UPDATE SET ms=ms+excluded.ms`, season, month, id, -total, season, month)
	return err
}

// SaveTrustCompletion checkpoints the login and successful tasks together.
func (s *SQLiteStore) SaveTrustCompletion(p PlayerData, month string, completed int) error {
	return s.saveSeasonDelta(p, TrustSeason, month, completed)
}

// SaveCaravan commits both gains and losses with the sale and FIFO cost removal.
func (s *SQLiteStore) SaveCaravan(p PlayerData, month string, profit int) error {
	return s.saveSeasonDelta(p, CaravanSeason, month, profit)
}

// SaveDiceWin commits the round, purse and single victory together.
func (s *SQLiteStore) SaveDiceWin(p PlayerData, month string) error {
	return s.saveSeasonDelta(p, DiceSeason, month, 1)
}

// SaveQuiz commits the answer cursor and its score delta atomically.
func (s *SQLiteStore) SaveQuiz(p PlayerData, month string, points int) error {
	return s.saveSeasonDelta(p, QuizSeason, month, points)
}

func (s *SQLiteStore) saveSeasonDelta(p PlayerData, event SpeedEvent, month string, delta int) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if err = savePlayerTx(context.Background(), tx, p); err != nil {
		return err
	}
	if err = addSeasonTotalTx(tx, event, month, p.AccountID, delta); err != nil {
		return err
	}
	return tx.Commit()
}

// SaveWeekly commits the action and its score together. A world tick queued
// across settlement belongs to the open week, never a paid week.
func (s *SQLiteStore) SaveWeekly(p PlayerData, week string, d WeeklyScore, month string, points int, fishEnd int64, season SpeedEvent) error {
	ctx := context.Background()
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if err = savePlayerTx(ctx, tx, p); err != nil {
		return err
	}
	// A paid craft or delivered cart counts once regardless of quality.
	total := 0
	switch season {
	case MineSeason:
		total = d.Ore
	case CraftSeason, EscortSeason, TreasureSeason, BountySeason, VaultSeason, WheelSeason, SpriteSeason, BeastSeason, ExpeditionSeason:
		total = 1
	}
	if total > 0 {
		if err = addSeasonTotalTx(tx, season, month, p.AccountID, total); err != nil {
			return err
		}
	}
	if season == FishSeason && d.Fish > 0 {
		if err := recordRushTx(tx, FishSeason, month, int64(FishScoreBase-d.Fish), p.AccountID); err != nil {
			return err
		}
	}
	// Never reopen a settled hour if a world was queued across the cutoff.
	if fishEnd > 0 && d.Fish > 0 {
		_, err = tx.Exec(`INSERT INTO fish_contest SELECT ?,?,? WHERE ?>coalesce((SELECT through FROM fish_clock),0)
		ON CONFLICT(ends,id) DO UPDATE SET grams=max(grams,excluded.grams)`, fishEnd, p.AccountID, d.Fish, fishEnd)
		if err != nil {
			return err
		}
	}
	if points > 0 {
		_, err = tx.Exec(`INSERT INTO race_seasons VALUES(max(?,coalesce((SELECT month FROM race_clock),'')),?,?)
		ON CONFLICT(month,id) DO UPDATE SET points=points+excluded.points`, month, p.AccountID, points)
		if err != nil {
			return err
		}
	}
	if week == "" {
		return tx.Commit()
	}
	_, err = tx.Exec(`INSERT INTO weekly_scores VALUES(max(?,coalesce((SELECT week FROM contest_clock),'')),?,?,?,?,?)
 ON CONFLICT(week,id) DO UPDATE SET fish=fish+excluded.fish, ore=ore+excluded.ore,
 race=CASE WHEN race=0 THEN excluded.race WHEN excluded.race=0 THEN race ELSE min(race,excluded.race) END,
 sprite=sprite+excluded.sprite`, week, p.AccountID, d.Fish, d.Ore, d.Race, d.Sprite)
	if err != nil {
		return err
	}
	return tx.Commit()
}

const weeklyQuery = `SELECT c.id,c.username,w.fish,w.ore,w.race,w.sprite FROM weekly_scores w JOIN characters c ON c.id=w.id WHERE w.week=? AND c.slot IS NOT NULL AND c.delete_at=0`

func weeklyRows(rows *sql.Rows, err error) ([]WeeklyScore, error) {
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var scores []WeeklyScore
	for rows.Next() {
		var d WeeklyScore
		if err := rows.Scan(&d.ID, &d.Name, &d.Fish, &d.Ore, &d.Race, &d.Sprite); err != nil {
			return nil, err
		}
		scores = append(scores, d)
	}
	return scores, rows.Err()
}
func (s *SQLiteStore) WeeklyScores(week string) ([]WeeklyScore, error) {
	return weeklyRows(s.db.Query(weeklyQuery, week))
}

// Consume each completed bucket in the same transaction as its reward mail.
// Catch up after downtime without ever settling a partial board.
func (s *SQLiteStore) SettleWeekly(current string, awards func(string, []WeeklyScore) []MailDraft) ([]Mail, error) {
	tx, err := s.db.Begin()
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	_, err = tx.Exec(`INSERT INTO contest_clock VALUES(1,?) ON CONFLICT(singleton) DO UPDATE SET week=excluded.week WHERE week<excluded.week`, current)
	if err != nil {
		return nil, err
	}
	var st Settlement
	for {
		var week string
		err = tx.QueryRow(`SELECT week FROM weekly_scores WHERE week<? ORDER BY week LIMIT 1`, current).Scan(&week)
		if errors.Is(err, sql.ErrNoRows) {
			break
		}
		if err != nil {
			return nil, err
		}
		rows, err := weeklyRows(tx.Query(weeklyQuery, week))
		if err != nil {
			return nil, err
		}
		st.Mail = append(st.Mail, awards(week, rows)...)
		if _, err = tx.Exec(`DELETE FROM weekly_scores WHERE week=?`, week); err != nil {
			return nil, err
		}
	}
	return commitMarket(context.Background(), tx, st)
}
