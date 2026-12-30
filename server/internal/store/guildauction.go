package store

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"time"

	"mirserver/internal/proto"
)

type RaidLot struct {
	Tpl, Count, Start, Step int
	Name                    string `yaml:"-"`
	Deadline                int64  `yaml:"-"`
}

var (
	ErrGuildBid     = errors.New("竞价已变更或拍卖已结束，请刷新")
	ErrGuildBalance = errors.New("可用贡献不足")
)

const lotFields = `id,tpl,name,quantity,price,CASE WHEN bidder=0 THEN opening ELSE price+step END,step,bidder,deadline`

func readLot(row interface{ Scan(...any) error }) (proto.GuildLot, error) {
	var l proto.GuildLot
	var deadline int64
	err := row.Scan(&l.Lot, &l.Tpl, &l.Name, &l.Count, &l.Price, &l.Next, &l.Step, &l.Bidder, &deadline)
	l.Left = max(0, deadline-time.Now().Unix())
	return l, err
}

func (db *SQLiteStore) GuildLots(ctx context.Context, gid int64) ([]proto.GuildLot, error) {
	rows, err := db.db.QueryContext(ctx, `SELECT `+lotFields+` FROM guild_lots WHERE guild_id=? ORDER BY id`, gid)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var lots []proto.GuildLot
	for rows.Next() {
		l, err := readLot(rows)
		if err != nil {
			return nil, err
		}
		lots = append(lots, l)
	}
	return lots, rows.Err()
}

// The leading bid is already included in guild_spent, so shop purchases
// cannot consume reserved points. Only the displaced bidder gets a refund.
func (db *SQLiteStore) BidGuildLot(ctx context.Context, id int64, b proto.GuildBid) error {
	tx, err := db.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	var balance int
	err = tx.QueryRowContext(ctx, `SELECT contribution-coalesce(spent,0) FROM guild_members LEFT JOIN guild_spent USING(account_id) WHERE guild_id=? AND account_id=?`, b.GuildID, id).Scan(&balance)
	if errors.Is(err, sql.ErrNoRows) {
		return ErrGuildMemberNotFound
	}
	if err != nil {
		return err
	}
	l, err := readLot(tx.QueryRowContext(ctx, `SELECT `+lotFields+` FROM guild_lots WHERE guild_id=? AND id=?`, b.GuildID, b.Lot))
	if errors.Is(err, sql.ErrNoRows) {
		return ErrGuildBid
	}
	if err != nil {
		return err
	}
	if l.Left == 0 || id == l.Bidder || b.Price != l.Next {
		return ErrGuildBid
	}
	if balance < b.Price {
		return ErrGuildBalance
	}
	if l.Bidder != 0 {
		if _, err = tx.ExecContext(ctx, `UPDATE guild_spent SET spent=spent-? WHERE account_id=?`, l.Price, l.Bidder); err != nil {
			return err
		}
	}
	if _, err = tx.ExecContext(ctx, `INSERT INTO guild_spent(account_id,spent) VALUES(?,?) ON CONFLICT(account_id) DO UPDATE SET spent=spent+excluded.spent`, id, b.Price); err != nil {
		return err
	}
	if _, err = tx.ExecContext(ctx, `UPDATE guild_lots SET price=?,bidder=? WHERE id=?`, b.Price, id, b.Lot); err != nil {
		return err
	}
	return tx.Commit()
}

// Delete and deliver atomically; an unsold lot simply expires. A zero guild
// means there is no more work due, including on the first tick after restart.
func (db *SQLiteStore) SettleGuildLot(ctx context.Context, now int64) (int64, Mail, error) {
	tx, err := db.db.BeginTx(ctx, nil)
	if err != nil {
		return 0, Mail{}, err
	}
	defer tx.Rollback()
	var gid int64
	var m Mail
	var a MailAttachment
	var name string
	var price int
	err = tx.QueryRowContext(ctx, `DELETE FROM guild_lots WHERE id=(SELECT id FROM guild_lots WHERE deadline<=? ORDER BY deadline LIMIT 1) RETURNING guild_id,bidder,tpl,quantity,name,price`, now).Scan(&gid, &m.AccountID, &a.TplID, &a.Count, &name, &price)
	if errors.Is(err, sql.ErrNoRows) {
		return 0, Mail{}, nil
	}
	if err != nil {
		return 0, Mail{}, err
	}
	if m.AccountID != 0 {
		m.Title = "战盟拍卖成交"
		m.Body = fmt.Sprintf("消耗 %d 贡献，竞得 %s × %d", price, name, a.Count)
		m.Attachments = []MailAttachment{a}
		raw, err := json.Marshal(m.Attachments)
		if err != nil {
			return 0, Mail{}, err
		}
		err = tx.QueryRowContext(ctx, `INSERT INTO mails(account_id,sender,title,body,attachments) VALUES(?,'战盟',?,?,?) RETURNING id`, m.AccountID, m.Title, m.Body, string(raw)).Scan(&m.ID)
		if err != nil {
			return 0, Mail{}, err
		}
	}
	return gid, m, tx.Commit()
}
