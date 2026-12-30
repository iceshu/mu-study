package store

import "context"

// One row per character, overwritten on their first watering of a new day.
func (s *SQLiteStore) BlessingWater(ctx context.Context, day string) (map[int64]int, error) {
	rows, err := s.db.QueryContext(ctx, `SELECT character_id, used FROM blessing_water WHERE day=?`, day)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	counts := make(map[int64]int)
	for rows.Next() {
		var id int64
		var used int
		if err := rows.Scan(&id, &used); err != nil {
			return nil, err
		}
		counts[id] = used
	}
	return counts, rows.Err()
}

func (s *SQLiteStore) SaveBlessingWater(ctx context.Context, day string, id int64, used int) error {
	_, err := s.db.ExecContext(ctx, `INSERT INTO blessing_water VALUES(?,?,?) ON CONFLICT(character_id) DO UPDATE SET day=excluded.day, used=excluded.used`, id, day, used)
	return err
}
