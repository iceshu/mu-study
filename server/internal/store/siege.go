package store

import (
	"encoding/json"
	"errors"
	"time"
)

func (s *SQLiteStore) RecordWarKill(event SpeedEvent, month string, id int64) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if err := addSeasonTotalTx(tx, event, month, id, 1); err != nil {
		return err
	}
	return tx.Commit()
}

type SiegeBid struct {
	ID     int64  `json:"id"`
	Name   string `json:"name"`
	Amount int    `json:"amount"`
}

// A raise spends the same balance as guild research, never lifetime XP.
func (s *SQLiteStore) RaiseSiegeBid(start, gid, account int64, step int) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	var xp int
	if err = tx.QueryRow(`SELECT exp FROM guilds WHERE id=? AND leader_account_id=?`, gid, account).Scan(&xp); err != nil {
		return errors.New("仅盟主可竞标")
	}
	supply, err := supplyRow(tx.QueryRow(`SELECT data FROM guild_supply WHERE guild_id=?`, gid))
	if err != nil {
		return err
	}
	if step <= 0 || xp+supply.RaidFunds-supply.Used < step {
		return errors.New("战盟资金不足")
	}
	if time.Now().Unix() >= start {
		return errors.New("竞标已截止")
	}
	supply.Used += step
	data, err := json.Marshal(supply)
	if err != nil {
		return err
	}
	if _, err = tx.Exec(`INSERT OR REPLACE INTO guild_supply VALUES(?,?)`, gid, string(data)); err != nil {
		return err
	}
	if _, err = tx.Exec(`INSERT INTO siege_bids VALUES(?,?,?) ON CONFLICT(start,guild_id) DO UPDATE SET amount=amount+excluded.amount`, start, gid, step); err != nil {
		return err
	}
	return tx.Commit()
}

func (s *SQLiteStore) SiegeBids(start int64, slots int) ([]SiegeBid, error) {
	rows, err := s.db.Query(`SELECT g.id,g.name,b.amount FROM siege_bids b JOIN guilds g ON g.id=b.guild_id WHERE b.start=? ORDER BY b.amount DESC,g.id LIMIT ?`, start, slots)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	bids := []SiegeBid{}
	for rows.Next() {
		var b SiegeBid
		if err := rows.Scan(&b.ID, &b.Name, &b.Amount); err != nil {
			return nil, err
		}
		bids = append(bids, b)
	}
	return bids, rows.Err()
}
