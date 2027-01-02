package store

import (
	"context"
	"database/sql"
	"errors"
)

type RushPlace struct {
	ID   int64  `json:"-"`
	Name string `json:"name"`
	Rank int    `json:"rank"`
	MS   int64  `json:"ms"`
}

type SpeedEvent string

const (
	BossRush     SpeedEvent = "boss"
	DungeonSpeed SpeedEvent = "dungeon"
	// Tower uses the same minimum-score ledger, keyed by month rather than week.
	TowerSeason    SpeedEvent = "tower"
	FishSeason     SpeedEvent = "fish"
	MineSeason     SpeedEvent = "mine"
	CraftSeason    SpeedEvent = "craft"
	FarmSeason     SpeedEvent = "farm"
	EscortSeason   SpeedEvent = "escort"
	TreasureSeason SpeedEvent = "treasure"
	DuelSeason     SpeedEvent = "duel"
	VaultSeason    SpeedEvent = "vault"
	WheelSeason    SpeedEvent = "wheel"
	QuizSeason     SpeedEvent = "quiz"
	DiceSeason     SpeedEvent = "dice"
	SpriteSeason   SpeedEvent = "sprite"
	BeastSeason    SpeedEvent = "beast"
	WallSeason     SpeedEvent = "wall"
	PacketSeason   SpeedEvent = "packet"
	RaidSeason     SpeedEvent = "raid"
	SiegeSeason    SpeedEvent = "siege"
	WarSeason      SpeedEvent = "war"
	FashionSeason  SpeedEvent = "fashion"
	TrialSeason    SpeedEvent = "trial"
	RealmSeason    SpeedEvent = "realm"
	BountySeason   SpeedEvent = "bounty"
	MarketSeason   SpeedEvent = "market"
	CaravanSeason  SpeedEvent = "caravan"
	ArenaSeason    SpeedEvent = "arena" // negative net points; positive totals qualify

	ExpeditionSeason SpeedEvent = "expedition"
	ChainSeason      SpeedEvent = "chain"
	TrustSeason      SpeedEvent = "trust"
)

// Record the whole party together so settlement cannot split a clear.
// SaveChainCompletion persists the character and its monthly chain completion atomically.
func (s *SQLiteStore) SaveChainCompletion(p PlayerData, month string) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if err = savePlayerTx(context.Background(), tx, p); err != nil {
		return err
	}
	if err = addSeasonTotalTx(tx, ChainSeason, month, p.AccountID, 1); err != nil {
		return err
	}
	return tx.Commit()
}

func (s *SQLiteStore) RecordRush(event SpeedEvent, week string, ms int64, ids ...int64) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	for _, id := range ids {
		if err := recordRushTx(tx, event, week, ms, id); err != nil {
			return err
		}
	}
	return tx.Commit()
}

func recordRushTx(tx *sql.Tx, event SpeedEvent, week string, ms, id int64) error {
	_, err := tx.Exec(`INSERT INTO weekly_speed(event,week,id,ms)
 SELECT ?,?,?,? WHERE (? > 0 OR ? = ?) AND NOT EXISTS(SELECT 1 FROM weekly_speed_clock WHERE event=? AND week>?)
 ON CONFLICT(event,week,id) DO UPDATE SET ms=excluded.ms WHERE excluded.ms<ms`, event, week, id, ms, ms, event, TowerSeason, event, week)
	return err
}

// Preview and settlement use the same deterministic tie breaker.
func rushPlaces(q interface {
	Query(string, ...any) (*sql.Rows, error)
}, event SpeedEvent, week string, me int64) ([]RushPlace, error) {
	rows, err := q.Query(`WITH board AS (
 SELECT c.id,c.username,b.ms,row_number() OVER (ORDER BY b.ms,c.id) AS place
 FROM weekly_speed b JOIN characters c ON c.id=b.id
 WHERE b.event=? AND b.week=? AND c.slot IS NOT NULL AND c.delete_at=0)
 SELECT id,username,ms,place FROM board WHERE (place<=3 AND (? NOT IN (?,?) OR ms<0)) OR id=? ORDER BY place`, event, week, event, ArenaSeason, CaravanSeason, me)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []RushPlace
	for rows.Next() {
		var p RushPlace
		if err := rows.Scan(&p.ID, &p.Name, &p.MS, &p.Rank); err != nil {
			return nil, err
		}
		out = append(out, p)
	}
	return out, rows.Err()
}

func (s *SQLiteStore) RushBoard(event SpeedEvent, week string, me int64) ([]RushPlace, error) {
	return rushPlaces(s.db, event, week, me)
}

func (s *SQLiteStore) SettleRush(event SpeedEvent, current string, award func(string, RushPlace) MailDraft) ([]Mail, error) {
	tx, err := s.db.Begin()
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	// Fence delayed hits from other maps in the same transaction as the mail.
	if _, err = tx.Exec(`INSERT INTO weekly_speed_clock VALUES(?,?) ON CONFLICT(event) DO UPDATE SET week=excluded.week WHERE week<excluded.week`, event, current); err != nil {
		return nil, err
	}
	var st Settlement
	for {
		var week string
		err = tx.QueryRow(`SELECT week FROM weekly_speed WHERE event=? AND week<? ORDER BY week LIMIT 1`, event, current).Scan(&week)
		if errors.Is(err, sql.ErrNoRows) {
			break
		}
		if err != nil {
			return nil, err
		}
		winners, err := rushPlaces(tx, event, week, 0)
		if err != nil {
			return nil, err
		}
		for _, p := range winners {
			st.Mail = append(st.Mail, award(week, p))
		}
		if _, err = tx.Exec(`DELETE FROM weekly_speed WHERE event=? AND week=?`, event, week); err != nil {
			return nil, err
		}
	}
	return commitMarket(context.Background(), tx, st)
}
