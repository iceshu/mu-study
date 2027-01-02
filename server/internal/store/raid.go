package store

// RaidBossLockout is a server-owned weekly clear for one raid boss.
type RaidBossLockout struct {
	CharacterID int64
	Raid        string
	Boss        string
	Week        string
	ClearedAt   int64
}

func (s *SQLiteStore) RaidBossLocked(characterID int64, raid, boss, week string) (bool, error) {
	var locked bool
	err := s.db.QueryRow(`SELECT EXISTS(SELECT 1 FROM raid_boss_lockouts WHERE character_id=? AND raid=? AND boss=? AND week>=?)`, characterID, raid, boss, week).Scan(&locked)
	return locked, err
}

// ClearRaidBoss is idempotent. A retry or a reconnect can never award a second clear.
func (s *SQLiteStore) ClearRaidBoss(characterID int64, raid, boss, week string, clearedAt int64) error {
	_, err := s.db.Exec(`INSERT INTO raid_boss_lockouts(character_id,raid,boss,week,cleared_at) VALUES(?,?,?,?,?) ON CONFLICT(character_id,raid,boss) DO UPDATE SET week=excluded.week,cleared_at=excluded.cleared_at WHERE week<excluded.week`, characterID, raid, boss, week, clearedAt)
	return err
}

func (s *SQLiteStore) RaidBossLockouts(characterID int64, raid, week string) ([]RaidBossLockout, error) {
	rows, err := s.db.Query(`SELECT character_id,raid,boss,week,cleared_at FROM raid_boss_lockouts WHERE character_id=? AND raid=? AND week>=? ORDER BY boss`, characterID, raid, week)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []RaidBossLockout
	for rows.Next() {
		var r RaidBossLockout
		if err := rows.Scan(&r.CharacterID, &r.Raid, &r.Boss, &r.Week, &r.ClearedAt); err != nil {
			return nil, err
		}
		out = append(out, r)
	}
	return out, rows.Err()
}
