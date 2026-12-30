package store

import "context"

// SaveDuel commits both sides of the gold transfer and their records together.
func (s *SQLiteStore) SaveDuel(a, b PlayerData) error {
	ctx := context.Background()
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	for _, p := range []PlayerData{a, b} {
		if err := savePlayerTx(ctx, tx, p); err != nil {
			return err
		}
	}
	return tx.Commit()
}
