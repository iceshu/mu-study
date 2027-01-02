package store

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
)

var ErrGone = errors.New("商品已售出、下架或到期")
var ErrLimit = errors.New("上架数量已达上限")

type Listing struct {
	Order      bool           `json:"order,omitempty"`
	Reserve    int            `json:"reserve,omitempty"`
	Origin     string         `json:"origin,omitempty"`
	BidMap     string         `json:"-"`
	Rate       int            `json:"rate"`
	Stall      bool           `json:"-"`
	StallID    int64          `json:"stallId,omitempty"`
	Increment  int            `json:"increment,omitempty"`
	Buyout     int            `json:"buyout,omitempty"`
	Bidder     int64          `json:"-"`
	Extensions int            `json:"-"`
	Minimum    int            `json:"minimum,omitempty"`
	MyBid      int            `json:"myBid,omitempty"`
	Leading    bool           `json:"leading,omitempty"`
	Watching   bool           `json:"watching,omitempty"`
	ID         int64          `json:"id"`
	Owner      int64          `json:"-"`
	Seller     string         `json:"seller"`
	Name       string         `json:"name"`
	Category   string         `json:"category"`
	Item       MailAttachment `json:"item"`
	Price      int            `json:"price"`
	Expires    int64          `json:"expires"`
	Mine       bool           `json:"mine"`
}

const MarketPageSize = 10

func (s *SQLiteStore) Browse(ctx context.Context, owner int64, category, search, sort string, page int) ([]Listing, error) {
	return s.BrowseMarket(ctx, owner, category, search, sort, page, 0, "")
}

const listingColumns = `id,seller,seller_name,name,category,item,price,expires,increment,buyout,coalesce(bidder,0),extensions,stall,buy_order,reserve,origin,bid_map`

func (s *SQLiteStore) BrowseMarket(ctx context.Context, owner int64, category, search, sort string, page int, viewer int64, scope string) ([]Listing, error) {
	filter := map[string]string{"auction": "increment>0", "bids": "a.bid>0", "watch": "a.watching=1"}[scope]
	if filter == "" {
		filter = "increment=0"
		if owner != 0 {
			filter = "1"
		}
	}
	filter = "stall=0 AND buy_order=0 AND " + filter
	if scope == "orders" {
		filter = "buy_order=1"
		if sort == "" {
			sort = "expensive"
		}
	}
	if scope == "stall" {
		filter = "stall=1"
		if sort == "" {
			sort = "seller"
		}
	}
	order := map[string]string{"seller": "seller", "price": "price", "expensive": "price DESC", "level": "coalesce(json_extract(item,'$.level'),0) DESC"}[sort]
	if sort == "ending" && (scope == "auction" || scope == "bids" || scope == "watch" || scope == "orders") {
		order = "expires ASC"
	}
	if order == "" {
		order = "id DESC"
	}
	rows, err := s.db.QueryContext(ctx, `SELECT `+listingColumns+`,coalesce(a.bid,0),coalesce(a.watching,0) FROM market LEFT JOIN auction_interest a ON a.listing=id AND a.viewer=?
 WHERE `+filter+` AND expires>unixepoch() AND (?=0 OR seller=?) AND (?='' OR category=?) AND instr(lower(name),lower(?))>0
 ORDER BY `+order+`,id DESC LIMIT ? OFFSET ?`, viewer, owner, owner, category, category, search, MarketPageSize+1, page*MarketPageSize)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []Listing{}
	for rows.Next() {
		l, err := scanListing(rows)
		l.Leading = viewer > 0 && l.Bidder == viewer
		if err != nil {
			return nil, err
		}
		out = append(out, l)
	}
	return out, rows.Err()
}

func scanListing(row interface{ Scan(...any) error }) (Listing, error) {
	var l Listing
	var raw string
	err := row.Scan(&l.ID, &l.Owner, &l.Seller, &l.Name, &l.Category, &raw, &l.Price, &l.Expires, &l.Increment, &l.Buyout, &l.Bidder, &l.Extensions, &l.Stall, &l.Order, &l.Reserve, &l.Origin, &l.BidMap, &l.MyBid, &l.Watching)
	if err == nil {
		if l.Stall {
			l.StallID = l.Owner
		}
		err = json.Unmarshal([]byte(raw), &l.Item)
	}
	return l, err
}

func savePlayerTx(ctx context.Context, tx *sql.Tx, p PlayerData) error {
	b, err := json.Marshal(p)
	if err != nil {
		return err
	}
	_, err = tx.ExecContext(ctx, saveCharacter, p.AccountID, string(b), p.LastSeen)
	return err
}

func (s *SQLiteStore) ListMarket(ctx context.Context, l Listing, limit int, p PlayerData) error {
	_, err := s.ListWithAlerts(ctx, l, limit, p, 0)
	return err
}

func (s *SQLiteStore) ListWithAlerts(ctx context.Context, l Listing, limit int, p PlayerData, cooldown int) ([]Mail, error) {
	return s.replaceListing(ctx, 0, l, limit, p, cooldown, nil)
}

// Relist replaces the ID so a pending purchase can never pay a revised price.
func (s *SQLiteStore) Relist(ctx context.Context, id int64, l Listing, limit int, p PlayerData, cooldown int) ([]Mail, error) {
	if id <= 0 {
		return nil, ErrGone
	}
	return s.replaceListing(ctx, id, l, limit, p, cooldown, nil)
}

func (s *SQLiteStore) replaceListing(ctx context.Context, id int64, l Listing, limit int, p PlayerData, cooldown int, match Match) ([]Mail, error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	if id != 0 {
		old, err := scanListing(tx.QueryRowContext(ctx, `DELETE FROM market WHERE id=? AND seller=? AND stall=? AND buy_order=0 AND increment=0 AND expires>unixepoch() RETURNING `+listingColumns+`,0,0`, id, p.AccountID, l.Stall))
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrGone
		}
		if err != nil {
			return nil, err
		}
		l.Item, l.Name, l.Category, l.Reserve = old.Item, old.Name, old.Category, old.Reserve
	}
	raw, err := json.Marshal(l.Item)
	if err != nil {
		return nil, err
	}
	res, err := tx.ExecContext(ctx, `INSERT INTO market(seller,seller_name,name,category,item,price,expires,increment,buyout,bidder,extensions,stall,buy_order,reserve,origin)
 SELECT ?,?,?,?,?,?,?,?,?,nullif(?,0),?,?,?,?,? WHERE (SELECT count(*) FROM market WHERE seller=? AND stall=? AND expires>unixepoch())<?`, p.AccountID, p.Name, l.Name, l.Category, string(raw), l.Price, l.Expires, l.Increment, l.Buyout, l.Bidder, l.Extensions, l.Stall, l.Order, l.Reserve, l.Origin, p.AccountID, l.Stall, limit)
	if err != nil {
		return nil, err
	}
	n, err := res.RowsAffected()
	if err != nil {
		return nil, err
	}
	if n == 0 {
		return nil, ErrLimit
	}
	if match != nil && !l.Stall && l.Increment == 0 {
		newID, err := res.LastInsertId()
		if err != nil {
			return nil, err
		}
		if sent, matched, err := cross(ctx, tx, newID, l, p, match); err != nil || matched {
			return sent, err
		}
	}
	drafts, err := priceAlerts(ctx, tx, l, p.AccountID, cooldown)
	if err != nil {
		return nil, err
	}
	return commitMarket(ctx, tx, Settlement{Player: &p, Mail: drafts})
}

type Settlement struct {
	SaleTax   int
	Sold      bool
	SaleMonth string // empty when market season is disabled
	Player    *PlayerData
	Mail      []MailDraft
}

// Settle consumes immutable escrow exactly once across all world goroutines.
// prepare must only stage changes (no DB calls); publish them after commit.
func (s *SQLiteStore) Settle(ctx context.Context, id int64, expired bool, prepare func(Listing) (Settlement, error)) ([]Mail, error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	l, err := scanListing(tx.QueryRowContext(ctx, `DELETE FROM market WHERE id=? AND (expires<=unixepoch())=? RETURNING `+listingColumns+`,0,0`, id, expired))
	if errors.Is(err, sql.ErrNoRows) {
		return nil, ErrGone
	}
	if err != nil {
		return nil, err
	}
	st, err := prepare(l)
	if err != nil {
		return nil, err
	}
	if st.Sold {
		if l.Order {
			// The fulfilling character is the seller, not the escrow owner.
			l.Owner = st.Player.AccountID
		}
		if l.Stall {
			if l.Reserve > 0 {
				// Replace the consumed ID so duplicate buys cannot take the next batch.
				raw, err := json.Marshal(l.Item)
				if err != nil {
					return nil, err
				}
				_, err = tx.ExecContext(ctx, `INSERT INTO market(seller,seller_name,name,category,item,price,expires,stall,reserve,origin) VALUES(?,?,?,?,?,?,?,1,?,?)`, l.Owner, l.Seller, l.Name, l.Category, string(raw), l.Price, l.Expires, l.Reserve-1, l.Origin)
				if err != nil {
					return nil, err
				}
			}
			if err = recordStallSale(ctx, tx, l, st.SaleTax); err != nil {
				return nil, err
			}
		}
		if err = recordSale(ctx, tx, l, st.SaleMonth, st.SaleTax); err != nil {
			return nil, err
		}
	}
	return commitMarket(ctx, tx, st)
}

func commitMarket(ctx context.Context, tx *sql.Tx, st Settlement) ([]Mail, error) {
	if st.Player != nil {
		if err := savePlayerTx(ctx, tx, *st.Player); err != nil {
			return nil, err
		}
	}
	var sent []Mail
	for _, m := range st.Mail {
		raw, err := json.Marshal(m.Attachments)
		if err != nil {
			return nil, err
		}
		var mid int64
		err = tx.QueryRowContext(ctx, `INSERT INTO mails(account_id,title,body,attachments) VALUES(?,?,?,?) RETURNING id`, m.AccountID, m.Title, m.Body, string(raw)).Scan(&mid)
		if err != nil {
			return nil, err
		}
		sent = append(sent, Mail{ID: mid, AccountID: m.AccountID, Title: m.Title, Body: m.Body})
	}
	if err := tx.Commit(); err != nil {
		return nil, err
	}
	return sent, nil
}

func (s *SQLiteStore) ExpiredMarket(ctx context.Context) ([]int64, error) {
	rows, err := s.db.QueryContext(ctx, `SELECT id FROM market WHERE expires<=unixepoch() ORDER BY expires LIMIT 32`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var ids []int64
	for rows.Next() {
		var id int64
		if err := rows.Scan(&id); err != nil {
			return nil, err
		}
		ids = append(ids, id)
	}
	return ids, rows.Err()
}
