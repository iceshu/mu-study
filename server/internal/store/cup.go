package store

import (
	"database/sql"
	"encoding/json"
	"errors"
	"slices"
)

// Only the public match log leaves the server. Combat stats are frozen on
// registration, so going offline cannot dodge a loss or stall a bracket.
type Fighter struct {
	ID, Owner                        int64
	Name                             string
	HP, Low, Atk, Def, Magic, Resist int
}
type CupMatch struct {
	Round  int      `json:"round"`
	A      string   `json:"a"`
	B      string   `json:"b"`
	Winner string   `json:"winner"`
	Rounds [][2]int `json:"rounds"`
}
type Cup struct {
	Start    int64
	Fighters []Fighter
	Alive    []Fighter
	Log      []CupMatch
	Round    int
	Finished bool
}

func readCup(tx *sql.Tx, start int64) (Cup, error) {
	c := Cup{Start: start, Log: []CupMatch{}}
	var data string
	err := tx.QueryRow(`SELECT data FROM duel_cups WHERE start=?`, start).Scan(&data)
	if errors.Is(err, sql.ErrNoRows) {
		return c, nil
	}
	if err != nil {
		return c, err
	}
	err = json.Unmarshal([]byte(data), &c)
	return c, err
}
func saveCup(tx *sql.Tx, c Cup) error {
	data, err := json.Marshal(c)
	if err != nil {
		return err
	}
	_, err = tx.Exec(`INSERT OR REPLACE INTO duel_cups VALUES(?,?,?)`, c.Start, string(data), c.Finished)
	if err != nil {
		return err
	}
	return tx.Commit()
}
func (s *SQLiteStore) CupAction(start, now int64, day, action string, f Fighter) (Cup, error) {
	tx, err := s.db.Begin()
	if err != nil {
		return Cup{}, err
	}
	defer tx.Rollback()
	c, err := readCup(tx, start)
	if err != nil || action == "info" {
		return c, err
	}
	if now >= start || c.Finished || c.Round != 0 {
		return c, ErrPvP
	}
	if err = tx.QueryRow(`SELECT owner,username FROM characters WHERE id=? AND slot IS NOT NULL AND delete_at=0`, f.ID).Scan(&f.Owner, &f.Name); err != nil {
		return c, err
	}
	switch action {
	case "join":
		if len(c.Fighters) >= 4 || f.HP <= 0 {
			return c, ErrPvP
		}
		for _, other := range c.Fighters {
			if other.Owner == f.Owner {
				return c, ErrPvP
			}
		}
		res, err := tx.Exec(`INSERT OR IGNORE INTO cup_entries VALUES(?,?,?)`, day, f.Owner, start)
		if err != nil {
			return c, err
		}
		if n, _ := res.RowsAffected(); n != 1 {
			return c, ErrPvP
		}
		c.Fighters = append(c.Fighters, f)
	case "leave":
		i := slices.IndexFunc(c.Fighters, func(p Fighter) bool { return p.ID == f.ID })
		if i < 0 {
			return c, ErrPvP
		}
		if _, err = tx.Exec(`DELETE FROM cup_entries WHERE start=? AND owner=?`, start, f.Owner); err != nil {
			return c, err
		}
		c.Fighters = slices.Delete(c.Fighters, i, i+1)
	default:
		return c, ErrPvP
	}
	return c, saveCup(tx, c)
}

func (s *SQLiteStore) DueCups(now int64) ([]int64, error) {
	rows, err := s.db.Query(`SELECT start FROM duel_cups WHERE finished=0 AND start<=? ORDER BY start`, now)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var starts []int64
	for rows.Next() {
		var start int64
		if err = rows.Scan(&start); err != nil {
			return nil, err
		}
		starts = append(starts, start)
	}
	return starts, rows.Err()
}

const CupInterval = 30

// Re-read inside the settlement transaction. A late tick can catch up both
// rounds, but a retry cannot award the same victory twice.
func (s *SQLiteStore) AdvanceCup(start, now int64, season string, fight func(Fighter, Fighter) ([][2]int, bool)) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	c, err := readCup(tx, start)
	if err != nil || c.Finished || now < start+int64(c.Round)*CupInterval {
		return err
	}
	if len(c.Fighters) < 2 {
		c.Finished = true
		if _, err = tx.Exec(`DELETE FROM cup_entries WHERE start=?`, start); err != nil {
			return err
		}
		return saveCup(tx, c)
	}
	if c.Round == 0 {
		c.Alive = c.Fighters
	}
	for len(c.Alive) > 1 && now >= start+int64(c.Round)*CupInterval {
		c.Round++
		var next []Fighter
		for i := 0; i < len(c.Alive); i += 2 {
			a := c.Alive[i]
			if i+1 == len(c.Alive) {
				next = append(next, a)
				continue
			}
			b := c.Alive[i+1]
			rounds, first := fight(a, b)
			winner := b
			if first {
				winner = a
			}
			next = append(next, winner)
			c.Log = append(c.Log, CupMatch{c.Round, a.Name, b.Name, winner.Name, rounds})
			if season != "" {
				if err = addSeasonTotalTx(tx, DuelSeason, season, winner.ID, 1); err != nil {
					return err
				}
			}
		}
		c.Alive = next
	}
	if len(c.Alive) == 1 {
		c.Finished = true
		if err = prize(tx, c.Alive[0].ID, "切磋锦标赛 · 冠军", 3000); err != nil {
			return err
		}
	}
	return saveCup(tx, c)
}
