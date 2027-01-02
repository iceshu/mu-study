package store

import (
	"context"
	"database/sql"
	"errors"
)

// Acquire the SQLite writer before reading the current high bid. A concurrent
// bid, cancellation or expiry can never settle against the same escrow.
func (s *SQLiteStore) Bid(ctx context.Context, id int64, prepare func(*Listing, int64) (Settlement, error)) ([]Mail, error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	l, err := scanListing(tx.QueryRowContext(ctx, `UPDATE market SET price=price WHERE id=? AND increment>0 AND expires>unixepoch() RETURNING `+listingColumns+`,0,0`, id))
	if errors.Is(err, sql.ErrNoRows) {
		return nil, ErrGone
	}
	if err != nil {
		return nil, err
	}
	var now int64
	if err = tx.QueryRowContext(ctx, `SELECT unixepoch()`).Scan(&now); err != nil {
		return nil, err
	}
	if now >= l.Expires {
		return nil, ErrGone
	}
	st, err := prepare(&l, now)
	if err != nil {
		return nil, err
	}
	if l.Price == l.Buyout {
		if err = recordSale(ctx, tx, l, st.SaleMonth, st.SaleTax); err != nil {
			return nil, err
		}
		_, err = tx.ExecContext(ctx, `DELETE FROM market WHERE id=?`, id)
	} else {
		_, err = tx.ExecContext(ctx, `UPDATE market SET price=?,bidder=?,expires=?,extensions=?,bid_map=? WHERE id=?`, l.Price, l.Bidder, l.Expires, l.Extensions, l.BidMap, id)
		if err == nil {
			_, err = tx.ExecContext(ctx, `INSERT INTO auction_interest(listing,viewer,bid) VALUES(?,?,?) ON CONFLICT(listing,viewer) DO UPDATE SET bid=excluded.bid`, id, l.Bidder, l.Price)
		}
	}
	if err != nil {
		return nil, err
	}
	return commitMarket(ctx, tx, st)
}

func (s *SQLiteStore) Watch(ctx context.Context, id, viewer int64, on bool) error {
	res, err := s.db.ExecContext(ctx, `INSERT INTO auction_interest(listing,viewer,watching) SELECT id,?,? FROM market WHERE id=? AND increment>0 AND expires>unixepoch() ON CONFLICT(listing,viewer) DO UPDATE SET watching=excluded.watching`, viewer, on, id)
	if err != nil {
		return err
	}
	n, err := res.RowsAffected()
	if err == nil && n == 0 {
		return ErrGone
	}
	return err
}

// At most one reminder per interested character per auction, even after
// extensions or restarts. The flag and the inbox entry commit together.
func (s *SQLiteStore) Ending(ctx context.Context, seconds int) ([]Mail, error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	rows, err := tx.QueryContext(ctx, `UPDATE auction_interest SET notified=1 WHERE rowid IN (
 SELECT a.rowid FROM market m JOIN auction_interest a ON a.listing=m.id
 WHERE m.expires>unixepoch() AND m.expires<=unixepoch()+? AND a.notified=0 AND (a.watching OR a.viewer=m.bidder) ORDER BY m.expires LIMIT 64)
 RETURNING viewer,(SELECT name FROM market WHERE id=listing)`, seconds)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var st Settlement
	for rows.Next() {
		var m MailDraft
		var name string
		if err = rows.Scan(&m.AccountID, &name); err != nil {
			return nil, err
		}
		m.Title = "拍卖 · 即将结束"
		m.Body = name + " 即将结束竞拍，请前往交易行查看。"
		m.Attachments = []MailAttachment{}
		st.Mail = append(st.Mail, m)
	}
	if err = rows.Err(); err != nil {
		return nil, err
	}
	return commitMarket(ctx, tx, st)
}
