package store

import "context"

// Neither age nor read state may destroy unclaimed escrow or rewards.
const disposableMail = ` AND (is_claimed=1 OR attachments='[]')`

func (s *SQLiteStore) CleanupMail(ctx context.Context, id int64, days int, deleteRead bool) (int64, error) {
	q := `DELETE FROM mails WHERE account_id=?` + disposableMail
	args := []any{id}
	if deleteRead {
		q += ` AND is_read=1`
	} else if days > 0 {
		q += ` AND created_at <= datetime('now', ? || ' days')`
		args = append(args, -days)
	} else {
		return 0, nil
	}
	res, err := s.db.ExecContext(ctx, q, args...)
	if err != nil {
		return 0, err
	}
	return res.RowsAffected()
}

func (s *SQLiteStore) UnreadMail(ctx context.Context, id int64) (int, error) {
	var count int
	err := s.db.QueryRowContext(ctx, `SELECT count(*) FROM mails WHERE account_id=? AND is_read=0`, id).Scan(&count)
	return count, err
}
