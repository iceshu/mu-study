package store

import (
	"context"
	"database/sql"
	"errors"
)

const exchangeMigration = `CREATE INDEX IF NOT EXISTS market_cross ON market(buy_order,json_extract(item,'$.tplId'),json_extract(item,'$.count'),price,id) WHERE stall=0 AND increment=0;
CREATE TABLE IF NOT EXISTS market_hours(tpl INTEGER, bucket INTEGER, first INTEGER, high INTEGER, low INTEGER, last INTEGER, volume INTEGER, turnover INTEGER, trades INTEGER, PRIMARY KEY(tpl,bucket));
CREATE TABLE IF NOT EXISTS market_sink(day INTEGER PRIMARY KEY, burned INTEGER NOT NULL);`

const FestivalGoal = 50000

// UTC days, like the daily candles. A successful settlement never mints the tax back.
func (s *SQLiteStore) TaxToday(ctx context.Context, now int64) (int64, error) {
	var n int64
	err := s.db.QueryRowContext(ctx, `SELECT coalesce((SELECT burned FROM market_sink WHERE day=?),0)`, now/86400).Scan(&n)
	return n, err
}

type Hour struct {
	Candle
	Turnover int64 `json:"turnover"`
	Trades   int64 `json:"trades"`
}

func recordExchange(ctx context.Context, tx *sql.Tx, l Listing, tax int) error {
	u := unitPrice(l)
	if _, err := tx.ExecContext(ctx, `INSERT INTO market_hours VALUES(?,unixepoch()/3600,?,?,?,?,?,?,1) ON CONFLICT(tpl,bucket) DO UPDATE SET high=max(high,excluded.high),low=min(low,excluded.low),last=excluded.last,volume=volume+excluded.volume,turnover=turnover+excluded.turnover,trades=trades+1`, l.Item.TplID, u, u, u, u, l.Item.Count, l.Price); err != nil {
		return err
	}
	if _, err := tx.ExecContext(ctx, `DELETE FROM market_hours WHERE tpl=? AND bucket<unixepoch()/3600-23`, l.Item.TplID); err != nil {
		return err
	}
	_, err := tx.ExecContext(ctx, `INSERT INTO market_sink VALUES(unixepoch()/86400,?) ON CONFLICT(day) DO UPDATE SET burned=burned+excluded.burned`, tax)
	return err
}

func (s *SQLiteStore) Hourly(ctx context.Context, tpl int) ([]Hour, error) {
	rows, err := s.db.QueryContext(ctx, `SELECT bucket*3600,first,high,low,last,volume,turnover,trades FROM market_hours WHERE tpl=? AND bucket>=unixepoch()/3600-23 ORDER BY bucket`, tpl)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []Hour{}
	for rows.Next() {
		var h Hour
		if err = rows.Scan(&h.Day, &h.Open, &h.High, &h.Low, &h.Close, &h.Volume, &h.Turnover, &h.Trades); err != nil {
			return nil, err
		}
		out = append(out, h)
	}
	return out, rows.Err()
}

// Match runs under the writer lock after escrow insertion. The resting price wins;
// exact lots preserve the original whole-order cancellation and rounding rules.
type Match func(ask, bid Listing, price int) Settlement

func (s *SQLiteStore) PostMarket(ctx context.Context, id int64, l Listing, limit int, p PlayerData, cooldown int, match Match) ([]Mail, error) {
	return s.replaceListing(ctx, id, l, limit, p, cooldown, match)
}

func cross(ctx context.Context, tx *sql.Tx, id int64, l Listing, p PlayerData, match Match) ([]Mail, bool, error) {
	direction := "price>=? ORDER BY price DESC,id"
	if l.Order {
		direction = "price<=? ORDER BY price,id"
	}
	other, err := scanListing(tx.QueryRowContext(ctx, `DELETE FROM market WHERE id=(SELECT id FROM market WHERE stall=0 AND increment=0 AND buy_order=? AND json_extract(item,'$.tplId')=? AND json_extract(item,'$.count')=? AND seller<>? AND expires>unixepoch() AND `+direction+` LIMIT 1) RETURNING `+listingColumns+`,0,0`, !l.Order, l.Item.TplID, l.Item.Count, p.AccountID, l.Price))
	if errors.Is(err, sql.ErrNoRows) {
		return nil, false, nil
	}
	if err != nil {
		return nil, false, err
	}
	if _, err = tx.ExecContext(ctx, `DELETE FROM market WHERE id=?`, id); err != nil {
		return nil, false, err
	}
	l.Owner = p.AccountID
	ask, bid := l, other
	if l.Order {
		ask, bid = other, l
	}
	st := match(ask, bid, other.Price)
	st.Player = &p
	ask.Price = other.Price
	if err = recordSale(ctx, tx, ask, st.SaleMonth, st.SaleTax); err != nil {
		return nil, false, err
	}
	sent, err := commitMarket(ctx, tx, st)
	return sent, true, err
}
