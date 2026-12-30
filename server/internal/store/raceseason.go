package store

import "context"

func (s *SQLiteStore) RacePoints(month string, id int64) (int, error) {
	var n int
	err := s.db.QueryRow(`SELECT coalesce(sum(points),0) FROM race_seasons WHERE month=? AND id=?`, month, id).Scan(&n)
	return n, err
}

// Advance the watermark, consume completed months and deliver mail atomically.
func (s *SQLiteStore) SettleRaceSeason(current string, award func(string, int64, int) *MailDraft) ([]Mail, error) {
	tx, err := s.db.Begin()
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	if _, err = tx.Exec(`INSERT INTO race_clock VALUES(1,?) ON CONFLICT(singleton) DO UPDATE SET month=excluded.month WHERE month<excluded.month`, current); err != nil {
		return nil, err
	}
	rows, err := tx.Query(`SELECT month,r.id,points FROM race_seasons r JOIN characters c ON c.id=r.id WHERE month<? AND c.slot IS NOT NULL AND c.delete_at=0 ORDER BY month,r.id`, current)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var st Settlement
	for rows.Next() {
		var month string
		var id int64
		var points int
		if err = rows.Scan(&month, &id, &points); err != nil {
			return nil, err
		}
		if m := award(month, id, points); m != nil {
			st.Mail = append(st.Mail, *m)
		}
	}
	if err = rows.Err(); err != nil {
		return nil, err
	}
	if _, err = tx.Exec(`DELETE FROM race_seasons WHERE month<?`, current); err != nil {
		return nil, err
	}
	return commitMarket(context.Background(), tx, st)
}
