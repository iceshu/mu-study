package store

import (
	"context"
	"database/sql"
)

const tradeDepthMigration = `ALTER TABLE market ADD buy_order INTEGER NOT NULL DEFAULT 0;
ALTER TABLE market ADD reserve INTEGER NOT NULL DEFAULT 0;
ALTER TABLE market ADD origin TEXT NOT NULL DEFAULT '';
ALTER TABLE market ADD bid_map TEXT NOT NULL DEFAULT '';
CREATE TABLE market_daily(tpl INTEGER, day INTEGER, first INTEGER, high INTEGER, low INTEGER, last INTEGER, volume INTEGER, PRIMARY KEY(tpl,day));`

// UTC daily unit prices, independent of the rolling 20-sale tape.
type Candle struct {
	Day    int64 `json:"day"`
	Open   int   `json:"open"`
	High   int   `json:"high"`
	Low    int   `json:"low"`
	Close  int   `json:"close"`
	Volume int64 `json:"volume"`
}

func recordCandle(ctx context.Context, tx *sql.Tx, l Listing) error {
	u := unitPrice(l)
	_, err := tx.ExecContext(ctx, `INSERT INTO market_daily VALUES(?,unixepoch()/86400,?,?,?,?,?) ON CONFLICT(tpl,day) DO UPDATE SET high=max(high,excluded.high),low=min(low,excluded.low),last=excluded.last,volume=volume+excluded.volume`, l.Item.TplID, u, u, u, u, l.Item.Count)
	if err != nil {
		return err
	}
	_, err = tx.ExecContext(ctx, `DELETE FROM market_daily WHERE tpl=? AND day<unixepoch()/86400-29`, l.Item.TplID)
	return err
}

func (s *SQLiteStore) Daily(ctx context.Context, tpl int) ([]Candle, error) {
	rows, err := s.db.QueryContext(ctx, `SELECT day*86400,first,high,low,last,volume FROM market_daily WHERE tpl=? AND day>=unixepoch()/86400-29 ORDER BY day`, tpl)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []Candle{}
	for rows.Next() {
		var c Candle
		if err = rows.Scan(&c.Day, &c.Open, &c.High, &c.Low, &c.Close, &c.Volume); err != nil {
			return nil, err
		}
		out = append(out, c)
	}
	return out, rows.Err()
}
