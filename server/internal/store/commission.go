package store

import (
	"context"
	"encoding/json"
	"errors"
	"time"
)

type Commission struct {
	ID        int64  `json:"id"`
	Owner     int64  `json:"owner"`
	OwnerName string `json:"ownerName"`
	Recipe    int    `json:"recipe"`
	Count     int    `json:"count"`
	Reward    int    `json:"reward"`
	Expires   int64  `json:"expires"`
	Crafter   int64  `json:"crafter"`
	Status    string `json:"status"`
}

var ErrCommission = errors.New("commission unavailable")

func (s *SQLiteStore) CreateCommission(ctx context.Context, c Commission) (Commission, error) {
	if c.Owner == 0 || c.Recipe <= 0 || c.Count < 1 || c.Count > 20 || c.Reward <= 0 || c.Expires <= time.Now().Unix() {
		return Commission{}, ErrCommission
	}
	var id int64
	err := s.db.QueryRowContext(ctx, `INSERT INTO commissions(owner,owner_name,recipe,count,reward,expires,status) VALUES(?,?,?,?,?,?, 'open') RETURNING id`, c.Owner, c.OwnerName, c.Recipe, c.Count, c.Reward, c.Expires).Scan(&id)
	c.ID = id
	c.Status = "open"
	return c, err
}
func (s *SQLiteStore) GetCommission(ctx context.Context, id int64) (Commission, error) {
	var c Commission
	err := s.db.QueryRowContext(ctx, `SELECT id,owner,owner_name,recipe,count,reward,expires,crafter,status FROM commissions WHERE id=?`, id).Scan(&c.ID, &c.Owner, &c.OwnerName, &c.Recipe, &c.Count, &c.Reward, &c.Expires, &c.Crafter, &c.Status)
	if err != nil {
		return Commission{}, ErrCommission
	}
	return c, nil
}

func (s *SQLiteStore) DeleteCommission(ctx context.Context, id, owner int64) error {
	result, err := s.db.ExecContext(ctx, `DELETE FROM commissions WHERE id=? AND owner=? AND status='open'`, id, owner)
	if err != nil {
		return err
	}
	n, err := result.RowsAffected()
	if err != nil || n != 1 {
		return ErrCommission
	}
	return nil
}

func (s *SQLiteStore) ListCommissions(ctx context.Context, now int64, owner int64) ([]Commission, error) {
	rows, err := s.db.QueryContext(ctx, `SELECT id,owner,owner_name,recipe,count,reward,expires,crafter,status FROM commissions WHERE expires>? AND status IN ('open','accepted') AND owner<>? ORDER BY id DESC`, now, owner)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []Commission{}
	for rows.Next() {
		var c Commission
		if err := rows.Scan(&c.ID, &c.Owner, &c.OwnerName, &c.Recipe, &c.Count, &c.Reward, &c.Expires, &c.Crafter, &c.Status); err != nil {
			return nil, err
		}
		out = append(out, c)
	}
	return out, rows.Err()
}
func (s *SQLiteStore) AcceptCommission(ctx context.Context, id, actor int64, now int64) (Commission, error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return Commission{}, err
	}
	defer tx.Rollback()
	var c Commission
	err = tx.QueryRowContext(ctx, `SELECT id,owner,owner_name,recipe,count,reward,expires,crafter,status FROM commissions WHERE id=?`, id).Scan(&c.ID, &c.Owner, &c.OwnerName, &c.Recipe, &c.Count, &c.Reward, &c.Expires, &c.Crafter, &c.Status)
	if err != nil || c.Owner == actor || c.Status != "open" || c.Expires <= now {
		return Commission{}, ErrCommission
	}
	r, err := tx.ExecContext(ctx, `UPDATE commissions SET crafter=?,status='accepted' WHERE id=? AND status='open' AND expires>?`, actor, id, now)
	if err != nil {
		return Commission{}, err
	}
	n, _ := r.RowsAffected()
	if n != 1 {
		return Commission{}, ErrCommission
	}
	c.Crafter = actor
	c.Status = "accepted"
	return c, tx.Commit()
}
func (s *SQLiteStore) CompleteCommissionWithMail(ctx context.Context, id, actor int64, recipe, count int, now int64, draft MailDraft) (Commission, error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return Commission{}, err
	}
	defer tx.Rollback()
	var c Commission
	err = tx.QueryRowContext(ctx, `SELECT id,owner,owner_name,recipe,count,reward,expires,crafter,status FROM commissions WHERE id=?`, id).Scan(&c.ID, &c.Owner, &c.OwnerName, &c.Recipe, &c.Count, &c.Reward, &c.Expires, &c.Crafter, &c.Status)
	if err != nil || c.Crafter != actor || c.Status != "accepted" || c.Expires <= now || c.Recipe != recipe || c.Count != count {
		return Commission{}, ErrCommission
	}
	if draft.AccountID != c.Owner || draft.Title == "" {
		return Commission{}, ErrCommission
	}
	sender := draft.Sender
	if sender == "" {
		sender = "系统"
	}
	attachments, err := json.Marshal(draft.Attachments)
	if err != nil {
		return Commission{}, err
	}
	if _, err = tx.ExecContext(ctx, `INSERT INTO mails(account_id,sender,title,body,attachments) VALUES(?,?,?,?,?)`, draft.AccountID, sender, draft.Title, draft.Body, string(attachments)); err != nil {
		return Commission{}, err
	}
	r, err := tx.ExecContext(ctx, `UPDATE commissions SET status='settled' WHERE id=? AND status='accepted' AND crafter=?`, id, actor)
	if err != nil {
		return Commission{}, err
	}
	n, _ := r.RowsAffected()
	if n != 1 {
		return Commission{}, ErrCommission
	}
	c.Status = "settled"
	return c, tx.Commit()
}

// CompleteCommission is retained for store callers that do not need a reward.
// Commission settlement in gameplay must use CompleteCommissionWithMail.
func (s *SQLiteStore) CompleteCommission(ctx context.Context, id, actor int64, recipe, count int, now int64) (Commission, error) {
	return s.CompleteCommissionWithMail(ctx, id, actor, recipe, count, now, MailDraft{})
}
