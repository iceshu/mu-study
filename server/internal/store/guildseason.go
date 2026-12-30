package store

import (
	"context"
	"database/sql"
	"errors"

	"mirserver/internal/proto"
)

// Guild IDs (not character IDs) own the negative contribution totals.
const guildBoard = `WITH board AS (
 SELECT g.id,g.name,-b.ms AS points,row_number() OVER (ORDER BY b.ms,g.id) AS place
 FROM weekly_speed b JOIN guilds g ON g.id=b.id
 WHERE event='guild' AND week=? AND ms<0)`

func (s *SQLiteStore) GuildBoard(month string, id int64) ([]proto.GuildPlace, error) {
	rows, err := s.db.Query(guildBoard+` SELECT * FROM board WHERE place<=3 OR id=? ORDER BY place`, month, id)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []proto.GuildPlace
	for rows.Next() {
		var p proto.GuildPlace
		if err = rows.Scan(&p.GuildID, &p.Name, &p.Points, &p.Rank); err != nil {
			return nil, err
		}
		out = append(out, p)
	}
	return out, rows.Err()
}

// Resolve membership and leadership at settlement, including offline recipients.
func (s *SQLiteStore) SettleGuildSeason(current string, award func(string, proto.GuildPlace, int64, bool) MailDraft) ([]Mail, error) {
	tx, err := s.db.Begin()
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	if _, err = tx.Exec(`INSERT INTO weekly_speed_clock VALUES('guild',?) ON CONFLICT(event) DO UPDATE SET week=excluded.week WHERE week<excluded.week`, current); err != nil {
		return nil, err
	}
	var st Settlement
	for {
		var month string
		err = tx.QueryRow(`SELECT week FROM weekly_speed WHERE event='guild' AND week<? ORDER BY week LIMIT 1`, current).Scan(&month)
		if errors.Is(err, sql.ErrNoRows) {
			break
		}
		if err != nil {
			return nil, err
		}
		rows, err := tx.Query(guildBoard+` SELECT b.*,m.account_id,m.account_id=g.leader_account_id FROM board b JOIN guilds g ON g.id=b.id JOIN guild_members m ON m.guild_id=b.id WHERE place<=3`, month)
		if err != nil {
			return nil, err
		}
		for rows.Next() {
			var p proto.GuildPlace
			var id int64
			var leader bool
			if err = rows.Scan(&p.GuildID, &p.Name, &p.Points, &p.Rank, &id, &leader); err != nil {
				rows.Close()
				return nil, err
			}
			st.Mail = append(st.Mail, award(month, p, id, leader))
		}
		if err = rows.Err(); err != nil {
			return nil, err
		}
		if _, err = tx.Exec(`DELETE FROM weekly_speed WHERE event='guild' AND week=?`, month); err != nil {
			return nil, err
		}
	}
	return commitMarket(context.Background(), tx, st)
}
