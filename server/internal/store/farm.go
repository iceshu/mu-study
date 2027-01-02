package store

import (
	"context"
	"database/sql"
	"encoding/json"
)

// Private, value-only counters travel with the character between maps.
type Garden struct {
	Seeds                  [6]int
	TeaDay                 string
	Pollen                 int
	GreetingDay            string
	Herbs, Harvests, Taken int
	Day                    string
	FoodUntil              int64
	RestUntil              int64
	RestBonus              int
	HelpDay                string
	Helped, Friendship     int
}

// Public plots live separately so visiting an offline or remote character
// never overwrites their character snapshot.
type Plot struct {
	Extra   int    `json:"extra,omitempty"`
	Seed    int    `json:"seed"`
	Ready   int64  `json:"ready"`
	Watered bool   `json:"watered"`
	Helper  string `json:"helper"`
	Thief   string `json:"thief"`
}
type Greeting struct {
	Name string `json:"name"`
	Day  string `json:"day"`
	Text string `json:"text"`
}

type House struct {
	Tea       int         `json:"tea"`
	Tips      int         `json:"tips"`
	LastGuest string      `json:"lastGuest"`
	Book      [6]Greeting `json:"book"`
	Level     int         `json:"level"`
	Tier      int         `json:"tier"`
	Owned     int         `json:"owned"`
	Placed    int         `json:"placed"`
}

type Farm struct {
	House  House
	Count  int
	Plots  [12]Plot
	Notice string
}

func (s *SQLiteStore) LoadFarm(owner int64) (Farm, error) {
	f := Farm{Count: 6}
	var raw string
	err := s.db.QueryRow(`SELECT plots FROM farms WHERE owner=?`, owner).Scan(&raw)
	if err == sql.ErrNoRows {
		return f, nil
	}
	if err != nil {
		return f, err
	}
	err = json.Unmarshal([]byte(raw), &f)
	return f, err
}

// Callers serialize read/modify/write under the realm's friend book lock.
func (s *SQLiteStore) SaveFarm(owner int64, f Farm, actor PlayerData) error {
	return s.SaveFarmWithHarvest(owner, f, actor, "")
}

// A nonempty month credits one owner harvest in the same transaction.
func (s *SQLiteStore) SaveFarmWithHarvest(owner int64, f Farm, actor PlayerData, month string) error {
	raw, err := json.Marshal(f)
	if err != nil {
		return err
	}
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if _, err = tx.Exec(`INSERT INTO farms VALUES(?,?) ON CONFLICT(owner) DO UPDATE SET plots=excluded.plots`, owner, string(raw)); err != nil {
		return err
	}
	if err = savePlayerTx(context.Background(), tx, actor); err != nil {
		return err
	}
	if month != "" && owner == actor.AccountID {
		if err = addSeasonTotalTx(tx, FarmSeason, month, owner, 1); err != nil {
			return err
		}
	}
	return tx.Commit()
}
