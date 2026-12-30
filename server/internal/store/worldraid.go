package store

import (
	"context"
	"database/sql"
)

type WorldRaidProgress struct{ Total, Used, Damage, Tier int }

// One transaction across all map actors: never publish damage without its tier mail.
func (s *SQLiteStore) WorldRaid(week string, id int64, strike func(*WorldRaidProgress) []MailDraft) (WorldRaidProgress, []Mail, error) {
	var p WorldRaidProgress
	tx, err := s.db.Begin()
	if err != nil {
		return p, nil, err
	}
	defer tx.Rollback()
	if err = tx.QueryRow(`SELECT COALESCE(SUM(damage),0) FROM worldraid WHERE week=?`, week).Scan(&p.Total); err != nil {
		return p, nil, err
	}
	err = tx.QueryRow(`SELECT used,damage,tier FROM worldraid WHERE id=? AND week=?`, id, week).Scan(&p.Used, &p.Damage, &p.Tier)
	if err != nil && err != sql.ErrNoRows {
		return p, nil, err
	}
	before := p.Used
	drafts := strike(&p)
	if p.Used == before {
		return p, nil, nil
	}
	_, err = tx.Exec(`INSERT INTO worldraid(id,week,used,damage,tier) VALUES(?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET week=excluded.week,used=excluded.used,damage=excluded.damage,tier=excluded.tier`, id, week, p.Used, p.Damage, p.Tier)
	if err != nil {
		return p, nil, err
	}
	sent, err := commitMarket(context.Background(), tx, Settlement{Mail: drafts})
	return p, sent, err
}
