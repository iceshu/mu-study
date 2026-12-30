package store

import "fmt"

func (s *SQLiteStore) CoupleLocked(a, b int64, week string) (bool, error) {
	var locked bool
	err := s.db.QueryRow(`SELECT EXISTS(SELECT 1 FROM couple_clear WHERE id IN (?,?) AND week>=?)`, a, b, week).Scan(&locked)
	return locked, err
}

// Character locks survive divorce, remarriage and friend removal. Neither
// participant spends a clear unless the shared friendship update commits.
func (s *SQLiteStore) ClearCouple(p FriendPair, week string, bonus int) (bool, error) {
	tx, err := s.db.Begin()
	if err != nil {
		return false, err
	}
	defer tx.Rollback()
	for _, id := range []int64{p.Lo, p.Hi} {
		res, err := tx.Exec(`INSERT INTO couple_clear VALUES(?,?) ON CONFLICT(id) DO UPDATE SET week=excluded.week WHERE week<excluded.week`, id, week)
		if err != nil {
			return false, err
		}
		n, err := res.RowsAffected()
		if err != nil || n != 1 {
			return false, err
		}
	}
	res, err := tx.Exec(`UPDATE friend_pair SET points=points+? WHERE lo=? AND hi=? AND sender=-1 AND blocks=0 AND points=?`, bonus, p.Lo, p.Hi, p.Points)
	if err != nil {
		return false, err
	}
	if n, err := res.RowsAffected(); err != nil || n != 1 {
		return false, fmt.Errorf("couple friendship changed")
	}
	return true, tx.Commit()
}
