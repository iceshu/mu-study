package store

import (
	"context"
	"database/sql"
	"errors"
)

const GuildRoleOfficer = "officer"

type GuildPin struct {
	ID, Expires  int64
	Author, Body string
	Readers      []int64
}

// A replacement gets a fresh ID, invalidating all existing membership receipts.
func (s *SQLiteStore) PublishPin(ctx context.Context, gid, actor int64, body string, expires int64) error {
	return pinChange(s.db.ExecContext(ctx, `INSERT OR REPLACE INTO guild_pin(guild_id,author,body,expires)
 SELECT guild_id,name,?,? FROM guild_members WHERE guild_id=? AND account_id=? AND role IN (?,?)`, body, expires, gid, actor, GuildRoleLeader, GuildRoleOfficer))
}

func (s *SQLiteStore) SetOfficer(ctx context.Context, gid, actor, target int64, promote bool) error {
	from, to := GuildRoleMember, GuildRoleOfficer
	if !promote {
		from, to = to, from
	}
	return pinChange(s.db.ExecContext(ctx, `UPDATE guild_members SET role=? WHERE guild_id=? AND account_id=? AND role=?
 AND EXISTS(SELECT 1 FROM guilds WHERE id=? AND leader_account_id=?)`, to, gid, target, from, gid, actor))
}

func (s *SQLiteStore) ReadPin(ctx context.Context, gid, actor, id, now int64) error {
	return pinChange(s.db.ExecContext(ctx, `UPDATE guild_members SET pin_read=? WHERE guild_id=? AND account_id=?
 AND EXISTS(SELECT 1 FROM guild_pin WHERE guild_id=? AND id=? AND expires>?)`, id, gid, actor, gid, id, now))
}

var ErrPinDenied = errors.New("pin permission or state changed")

func pinChange(res sql.Result, err error) error {
	if err != nil {
		return err
	}
	n, err := res.RowsAffected()
	if err == nil && n == 0 {
		return ErrPinDenied
	}
	return err
}

func (s *SQLiteStore) ActivePin(ctx context.Context, gid, now int64) (GuildPin, error) {
	var p GuildPin
	rows, err := s.db.QueryContext(ctx, `SELECT p.id,p.author,p.body,p.expires,m.account_id FROM guild_pin p
 LEFT JOIN guild_members m ON m.guild_id=p.guild_id AND m.pin_read=p.id
 WHERE p.guild_id=? AND p.expires>? ORDER BY m.account_id`, gid, now)
	if err != nil {
		return p, err
	}
	defer rows.Close()
	for rows.Next() {
		var reader sql.NullInt64
		if err := rows.Scan(&p.ID, &p.Author, &p.Body, &p.Expires, &reader); err != nil {
			return p, err
		}
		if reader.Valid {
			p.Readers = append(p.Readers, reader.Int64)
		}
	}
	return p, rows.Err()
}
