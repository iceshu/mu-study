package store

func (s *SQLiteStore) SetBossAlert(character int64, boss string, enabled bool) error {
	q := `DELETE FROM boss_alerts WHERE character=? AND boss=?`
	if enabled {
		q = `INSERT INTO boss_alerts(character,boss) VALUES(?,?) ON CONFLICT DO NOTHING`
	}
	_, err := s.db.Exec(q, character, boss)
	return err
}

func (s *SQLiteStore) BossAlerts(character int64) ([]string, error) {
	rows, err := s.db.Query(`SELECT boss FROM boss_alerts WHERE character=? ORDER BY boss`, character)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	ids := []string{}
	for rows.Next() {
		var id string
		if err := rows.Scan(&id); err != nil {
			return nil, err
		}
		ids = append(ids, id)
	}
	return ids, rows.Err()
}

func (s *SQLiteStore) BossSubscribers(boss string) ([]int64, error) {
	rows, err := s.db.Query(`SELECT character FROM boss_alerts JOIN characters ON characters.id=character WHERE boss=? AND slot IS NOT NULL AND delete_at=0`, boss)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var ids []int64
	for rows.Next() {
		var id int64
		if err := rows.Scan(&id); err != nil {
			return nil, err
		}
		ids = append(ids, id)
	}
	return ids, rows.Err()
}
