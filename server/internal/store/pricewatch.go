package store

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
)

const priceMigration = `CREATE TABLE price_history(id INTEGER PRIMARY KEY, tpl INTEGER NOT NULL, unit INTEGER NOT NULL, sold INTEGER NOT NULL);
CREATE INDEX price_recent ON price_history(tpl,id);
CREATE TABLE price_watch(viewer INTEGER REFERENCES characters(id) ON DELETE CASCADE, tpl INTEGER NOT NULL, ceiling INTEGER NOT NULL, notified INTEGER NOT NULL DEFAULT 0, PRIMARY KEY(viewer,tpl));
CREATE INDEX price_targets ON price_watch(tpl,ceiling);`

// Round up: a match guarantees the entire stack costs at most count * ceiling.
func unitPrice(l Listing) int { return 1 + (l.Price-1)/max(1, l.Item.Count) }

func recordSale(ctx context.Context, tx *sql.Tx, l Listing, month string, tax int) error {
	if err := recordExchange(ctx, tx, l, tax); err != nil {
		return err
	}
	if month != "" && !l.Stall {
		if err := addSeasonTotalTx(tx, MarketSeason, month, l.Owner, l.Price); err != nil {
			return err
		}
	}
	if err := recordCandle(ctx, tx, l); err != nil {
		return err
	}
	if _, err := tx.ExecContext(ctx, `INSERT INTO price_history(tpl,unit,sold) VALUES(?,?,unixepoch())`, l.Item.TplID, unitPrice(l)); err != nil {
		return err
	}
	_, err := tx.ExecContext(ctx, `DELETE FROM price_history WHERE tpl=? AND id IN (SELECT id FROM price_history WHERE tpl=? ORDER BY id DESC LIMIT -1 OFFSET 20)`, l.Item.TplID, l.Item.TplID)
	return err
}

func priceAlerts(ctx context.Context, tx *sql.Tx, l Listing, owner int64, cooldown int) ([]MailDraft, error) {
	if l.Increment != 0 || l.Order {
		return nil, nil
	}
	rows, err := tx.QueryContext(ctx, `UPDATE price_watch SET notified=unixepoch() WHERE tpl=? AND ceiling>=? AND viewer<>? AND notified<=unixepoch()-? RETURNING viewer`, l.Item.TplID, unitPrice(l), owner, cooldown)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	venue := "交易行"
	if l.Stall {
		venue = "交易行 → 摆摊"
	}
	var drafts []MailDraft
	for rows.Next() {
		var id int64
		if err := rows.Scan(&id); err != nil {
			return nil, err
		}
		drafts = append(drafts, MailDraft{AccountID: id, Title: "价格监控 · " + l.Name, Body: fmt.Sprintf("%s × %d 已上架，单价 %d 金，整组 %d 金。请前往%s查看，以实时库存为准。", l.Name, l.Item.Count, unitPrice(l), l.Price, venue)})
	}
	return drafts, rows.Err()
}

var ErrWatchLimit = errors.New("监控数量已达上限")

// Lowest competing fixed-price unit across both venues. Match the rounding
// used by alerts and history; exclude our own offers when changing prices.
func (s *SQLiteStore) MarketFloor(ctx context.Context, viewer int64, tpl int) (int, error) {
	var floor int
	err := s.db.QueryRowContext(ctx, `SELECT coalesce(min(1+(price-1)/max(1,json_extract(item,'$.count'))),0)
 FROM market WHERE buy_order=0 AND increment=0 AND expires>unixepoch() AND seller<>? AND json_extract(item,'$.tplId')=?`, viewer, tpl).Scan(&floor)
	return floor, err
}

type PricePoint struct {
	Unit int   `json:"unit"`
	Sold int64 `json:"sold"`
}

func (s *SQLiteStore) PriceWatch(ctx context.Context, viewer int64, action string, tpl, price, limit int) (map[int]int, []PricePoint, error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return nil, nil, err
	}
	defer tx.Rollback()
	switch action {
	case "set":
		_, err = tx.ExecContext(ctx, `INSERT INTO price_watch(viewer,tpl,ceiling) VALUES(?,?,?) ON CONFLICT(viewer,tpl) DO UPDATE SET ceiling=excluded.ceiling`, viewer, tpl, price)
	case "remove":
		_, err = tx.ExecContext(ctx, `DELETE FROM price_watch WHERE viewer=? AND tpl=?`, viewer, tpl)
	}
	if err != nil {
		return nil, nil, err
	}
	rows, err := tx.QueryContext(ctx, `SELECT tpl,ceiling FROM price_watch WHERE viewer=?`, viewer)
	if err != nil {
		return nil, nil, err
	}
	defer rows.Close()
	watches := map[int]int{}
	for rows.Next() {
		var id, p int
		if err = rows.Scan(&id, &p); err != nil {
			return nil, nil, err
		}
		watches[id] = p
	}
	if err = rows.Err(); err != nil {
		return nil, nil, err
	}
	if action == "set" && len(watches) > limit {
		return nil, nil, ErrWatchLimit
	}
	rows, err = tx.QueryContext(ctx, `SELECT unit,sold FROM price_history WHERE tpl=? ORDER BY id`, tpl)
	if err != nil {
		return nil, nil, err
	}
	defer rows.Close()
	points := []PricePoint{}
	for rows.Next() {
		var p PricePoint
		if err = rows.Scan(&p.Unit, &p.Sold); err != nil {
			return nil, nil, err
		}
		points = append(points, p)
	}
	if err = rows.Err(); err != nil {
		return nil, nil, err
	}
	return watches, points, tx.Commit()
}
