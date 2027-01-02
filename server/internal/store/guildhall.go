package store

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"mirserver/internal/proto"
)

const guildHallMigration = `CREATE TABLE IF NOT EXISTS guild_quests(guild_id INTEGER NOT NULL REFERENCES guilds(id) ON DELETE CASCADE, quest_id INTEGER NOT NULL, progress INTEGER NOT NULL DEFAULT 0, status TEXT NOT NULL DEFAULT 'available', PRIMARY KEY(guild_id,quest_id));`

var ErrGuildHallDenied = errors.New("guild hall permission denied")
var ErrGuildQuestState = errors.New("guild quest state changed")

func (s *SQLiteStore) GuildHall(ctx context.Context, gid int64) (proto.GuildHall, []proto.GuildQuest, error) {
	var h proto.GuildHall
	var exp int
	if err := s.db.QueryRowContext(ctx, `SELECT exp FROM guilds WHERE id=?`, gid).Scan(&exp); err != nil {
		return h, nil, err
	}
	level := 1
	rem := exp
	costs := []int{100, 300, 600, 1000, 1500, 2200, 3000, 4000, 5500}
	for _, c := range costs {
		if rem < c {
			break
		}
		rem -= c
		level++
	}
	h.Level = level
	h.Funds = exp
	h.MemberCap = 50 + (level-1)*5
	h.ExpBonusPct = level
	if level <= len(costs) {
		h.NextCost = costs[level-1] - rem
	}
	rows, err := s.db.QueryContext(ctx, `SELECT quest_id,progress,status FROM guild_quests WHERE guild_id=? ORDER BY quest_id`, gid)
	if err != nil {
		return h, nil, err
	}
	defer rows.Close()
	qs := []proto.GuildQuest{}
	for rows.Next() {
		var q proto.GuildQuest
		if err = rows.Scan(&q.ID, &q.Progress, &q.Status); err != nil {
			return h, nil, err
		}
		q.Title = fmt.Sprintf("战盟委托 #%d", q.ID)
		q.Kind = "donate"
		q.Target = 3
		q.Reward = 1000
		qs = append(qs, q)
	}
	return h, qs, rows.Err()
}
func (s *SQLiteStore) GuildHallAction(ctx context.Context, gid, actor int64, action string, id int) error {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	var role string
	if err = tx.QueryRow(`SELECT role FROM guild_members WHERE guild_id=? AND account_id=?`, gid, actor).Scan(&role); err != nil {
		return ErrGuildMemberNotFound
	}
	if action == "upgrade" && role != "leader" {
		return ErrGuildHallDenied
	}
	switch action {
	case "upgrade":
		var exp int
		if err = tx.QueryRow(`SELECT exp FROM guilds WHERE id=?`, gid).Scan(&exp); err != nil {
			return err
		}
		cost := 100
		if exp < cost {
			return ErrGuildFunds
		}
		if _, err = tx.Exec(`UPDATE guilds SET exp=exp-? WHERE id=?`, cost, gid); err != nil {
			return err
		}
	case "accept":
		res, e := tx.Exec(`INSERT OR IGNORE INTO guild_quests(guild_id,quest_id,status) VALUES(?,?, 'active')`, gid, id)
		if e != nil {
			return e
		}
		n, _ := res.RowsAffected()
		if n == 0 {
			return ErrGuildQuestState
		}
	case "claim":
		res, e := tx.Exec(`UPDATE guild_quests SET status='claimed' WHERE guild_id=? AND quest_id=? AND status='active' AND progress>=3`, gid, id)
		if e != nil {
			return e
		}
		n, _ := res.RowsAffected()
		if n == 0 {
			return ErrGuildQuestState
		}
	case "info", "quests":
	default:
		return ErrGuildQuestState
	}
	return tx.Commit()
}

var _ = json.Valid
var _ = sql.ErrNoRows
