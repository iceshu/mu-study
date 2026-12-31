package store

import "context"

// SaveDuel commits both sides of the gold transfer and their records together.
func (s *SQLiteStore) SaveDuel(winner, loser PlayerData, month string) error {
	ctx := context.Background()
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	for _, p := range []PlayerData{winner, loser} {
		if err := savePlayerTx(ctx, tx, p); err != nil {
			return err
		}
	}
	if month != "" {
		if err := addSeasonTotalTx(tx, DuelSeason, month, winner.AccountID, 1); err != nil {
			return err
		}
	}
	return tx.Commit()
}
