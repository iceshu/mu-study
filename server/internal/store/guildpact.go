package store

import (
	"context"

	"mirserver/internal/proto"
)

const guildPactMigration = `CREATE TABLE IF NOT EXISTS guild_pacts(
 sender INTEGER PRIMARY KEY REFERENCES guilds(id) ON DELETE CASCADE,
 recipient INTEGER NOT NULL REFERENCES guilds(id) ON DELETE CASCADE,
 active INTEGER NOT NULL DEFAULT 0, CHECK(sender<>recipient));
 CREATE INDEX IF NOT EXISTS pact_inbox ON guild_pacts(recipient);`

// Show all current relations first, then a rotating selection of free guilds.
func (s *SQLiteStore) GuildPartners(ctx context.Context, gid int64) ([]proto.GuildPartner, error) {
	rows, err := s.db.QueryContext(ctx, `WITH related AS (
 SELECT CASE WHEN sender=?1 THEN recipient ELSE sender END peer,
 CASE WHEN active THEN 'allied' WHEN sender=?1 THEN 'outgoing' ELSE 'incoming' END state
 FROM guild_pacts WHERE sender=?1 OR recipient=?1)
 SELECT g.id,g.name,coalesce(r.state,'open') FROM guilds g LEFT JOIN related r ON r.peer=g.id
 WHERE g.id<>?1 AND (r.peer IS NOT NULL OR (NOT EXISTS(SELECT 1 FROM related WHERE state IN ('allied','outgoing'))
 AND NOT EXISTS(SELECT 1 FROM guild_pacts WHERE active AND (sender=g.id OR recipient=g.id))))
 ORDER BY r.state IS NULL, r.state='incoming',CASE WHEN r.peer IS NULL THEN random() ELSE g.id END LIMIT 24`, gid)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []proto.GuildPartner{}
	for rows.Next() {
		var p proto.GuildPartner
		if err = rows.Scan(&p.ID, &p.Name, &p.State); err != nil {
			return nil, err
		}
		out = append(out, p)
	}
	return out, rows.Err()
}

// SQLiteStore serializes transactions on one connection. Only acceptance can
// form a pair, and consumes every outstanding proposal touching either side.
func (s *SQLiteStore) ChangePact(ctx context.Context, gid, actor, peer int64, action string) ([]int64, error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	var allowed bool
	if err = tx.QueryRowContext(ctx, `SELECT EXISTS(SELECT 1 FROM guilds WHERE id=? AND leader_account_id=?) AND EXISTS(SELECT 1 FROM guilds WHERE id=?)`, gid, actor, peer).Scan(&allowed); err != nil {
		return nil, err
	}
	if !allowed || gid == peer {
		return nil, ErrGuildStale
	}
	affected := []int64{gid, peer}
	var query string
	switch action {
	case "pact_offer":
		query = `INSERT INTO guild_pacts(sender,recipient) SELECT ?1,?2 WHERE (SELECT count(*) FROM guild_pacts WHERE recipient=?2)<20 AND NOT EXISTS(SELECT 1 FROM guild_pacts WHERE sender=?1 OR (sender=?2 AND recipient=?1) OR (active AND (sender=?2 OR recipient IN (?1,?2))))`
	case "pact_accept":
		query = `UPDATE guild_pacts SET active=1 WHERE recipient=?1 AND sender=?2 AND active=0`
	case "pact_decline":
		query = `DELETE FROM guild_pacts WHERE recipient=?1 AND sender=?2 AND active=0`
	case "pact_cancel":
		query = `DELETE FROM guild_pacts WHERE sender=?1 AND recipient=?2 AND active=0`
	case "pact_break":
		query = `DELETE FROM guild_pacts WHERE active AND ((sender=?1 AND recipient=?2) OR (sender=?2 AND recipient=?1))`
	default:
		return nil, ErrGuildStale
	}
	res, err := tx.ExecContext(ctx, query, gid, peer)
	if err != nil {
		return nil, err
	}
	if n, err := res.RowsAffected(); err != nil || n != 1 {
		return nil, ErrGuildStale
	}
	if action == "pact_accept" {
		rows, err := tx.QueryContext(ctx, `DELETE FROM guild_pacts WHERE active=0 AND (sender IN (?1,?2) OR recipient IN (?1,?2)) RETURNING sender,recipient`, gid, peer)
		if err != nil {
			return nil, err
		}
		defer rows.Close()
		for rows.Next() {
			var a, b int64
			if err = rows.Scan(&a, &b); err != nil {
				return nil, err
			}
			if a == gid || a == peer {
				a = b
			}
			affected = append(affected, a)
		}
		if err = rows.Err(); err != nil {
			return nil, err
		}
	}
	return affected, tx.Commit()
}
