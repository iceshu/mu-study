package store

import (
	"context"
	"database/sql"
)

const stallSalesMigration = `CREATE TABLE stall_sales(
 id INTEGER PRIMARY KEY, seller INTEGER NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
 name TEXT NOT NULL, level INTEGER NOT NULL, qty INTEGER NOT NULL,
 price INTEGER NOT NULL, tax INTEGER NOT NULL, sold INTEGER NOT NULL);
 CREATE INDEX stall_receipts ON stall_sales(seller,id);`

type StallSale struct {
	Name  string `json:"name"`
	Level int    `json:"level"`
	Count int    `json:"count"`
	Price int    `json:"price"`
	Tax   int    `json:"tax"`
	Sold  int64  `json:"sold"`
}

// Keep receipts independent of mail collection and later tax changes.
func recordStallSale(ctx context.Context, tx *sql.Tx, l Listing, tax int) error {
	if _, err := tx.ExecContext(ctx, `INSERT INTO stall_sales(seller,name,level,qty,price,tax,sold) VALUES(?,?,?,?,?,?,unixepoch())`, l.Owner, l.Name, l.Item.Level, l.Item.Count, l.Price, tax); err != nil {
		return err
	}
	_, err := tx.ExecContext(ctx, `DELETE FROM stall_sales WHERE id IN (SELECT id FROM stall_sales WHERE seller=? ORDER BY id DESC LIMIT -1 OFFSET 20)`, l.Owner)
	return err
}

func (s *SQLiteStore) StallSales(ctx context.Context, seller int64) ([]StallSale, error) {
	rows, err := s.db.QueryContext(ctx, `SELECT name,level,qty,price,tax,sold FROM stall_sales WHERE seller=? ORDER BY id DESC LIMIT 20`, seller)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var sales []StallSale
	for rows.Next() {
		var r StallSale
		if err := rows.Scan(&r.Name, &r.Level, &r.Count, &r.Price, &r.Tax, &r.Sold); err != nil {
			return nil, err
		}
		sales = append(sales, r)
	}
	return sales, rows.Err()
}
