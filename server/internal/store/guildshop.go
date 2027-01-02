package store

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
)

// Paid tracks rewarded tiers even if a member leaves and rejoins.
type RaidProgress struct {
	Defeated bool
	Week     string
	Damage   int
	Members  map[int64]int
	Paid     map[int64]int
}

// Lifetime experience and contribution stay intact for levels and rankings.
type GuildSupply struct {
	Allied    bool `json:"-"` // Read within ChangeSupply, never persisted in JSON.
	FeastDay  string
	MapWeek   string
	Captured  [5]bool
	NewLot    *RaidLot `json:"-"` // Transient: inserted in the same transaction as the killing blow.
	Raid      RaidProgress
	RaidFunds int
	Used      int
	Active    map[int]bool
	Stock     map[int]int
}
type GuildQuota struct {
	FeastGuild int64       `json:"feastGuild,omitempty"`
	Captures   int         `json:"captures,omitempty"`
	RaidHits   int         `json:"raidHits,omitempty"`
	Bought     map[int]int `json:"bought"`
	Taken      map[int]int `json:"taken"`
	Spent      int         `json:"-"` // Membership lifetime, stored separately from daily counts.
}

func supplyRow(row *sql.Row) (GuildSupply, error) {
	s := GuildSupply{Active: map[int]bool{}, Stock: map[int]int{}}
	var data string
	err := row.Scan(&data)
	if errors.Is(err, sql.ErrNoRows) {
		return s, nil
	}
	if err == nil {
		err = json.Unmarshal([]byte(data), &s)
	}
	return s, err
}

const quotaSQL = `SELECT m.account_id, coalesce(s.spent,0), coalesce(q.data,'{}') FROM guild_members m
 LEFT JOIN guild_spent s ON s.account_id=m.account_id
 LEFT JOIN guild_quota q ON q.account_id=m.account_id AND q.day=? WHERE m.guild_id=?`

func quotaRow(row interface{ Scan(...any) error }) (int64, GuildQuota, error) {
	var id int64
	var data string
	q := GuildQuota{Bought: map[int]int{}, Taken: map[int]int{}}
	err := row.Scan(&id, &q.Spent, &data)
	if err == nil {
		err = json.Unmarshal([]byte(data), &q)
	}
	return id, q, err
}

func (db *SQLiteStore) GuildSupply(ctx context.Context, gid int64, day string) (GuildSupply, map[int64]GuildQuota, error) {
	s, err := supplyRow(db.db.QueryRowContext(ctx, `SELECT data FROM guild_supply WHERE guild_id=?`, gid))
	if err != nil {
		return s, nil, err
	}
	rows, err := db.db.QueryContext(ctx, quotaSQL, day, gid)
	if err != nil {
		return s, nil, err
	}
	defer rows.Close()
	quotas := map[int64]GuildQuota{}
	for rows.Next() {
		id, q, err := quotaRow(rows)
		if err != nil {
			return s, nil, err
		}
		quotas[id] = q
	}
	return s, quotas, rows.Err()
}

type SupplyChange func(exp, contribution int, leader bool, s *GuildSupply, q *GuildQuota) (*MailDraft, error)

// Membership, permissions, balances, quota and delivery share one transaction.
// Daily quota (unlike spending) follows the character through guild changes.
func (db *SQLiteStore) ChangeSupply(ctx context.Context, gid, id int64, day string, change SupplyChange) (int64, error) {
	tx, err := db.db.BeginTx(ctx, nil)
	if err != nil {
		return 0, err
	}
	defer tx.Rollback()
	var exp, points int
	var leader bool
	err = tx.QueryRowContext(ctx, `SELECT g.exp,m.contribution,g.leader_account_id=m.account_id FROM guild_members m JOIN guilds g ON g.id=m.guild_id WHERE g.id=? AND m.account_id=?`, gid, id).Scan(&exp, &points, &leader)
	if errors.Is(err, sql.ErrNoRows) {
		return 0, ErrGuildMemberNotFound
	}
	if err != nil {
		return 0, err
	}
	s, err := supplyRow(tx.QueryRowContext(ctx, `SELECT data FROM guild_supply WHERE guild_id=?`, gid))
	if err != nil {
		return 0, err
	}
	_, q, err := quotaRow(tx.QueryRowContext(ctx, quotaSQL+` AND m.account_id=?`, day, gid, id))
	if err != nil {
		return 0, err
	}
	if err = tx.QueryRowContext(ctx, `SELECT EXISTS(SELECT 1 FROM guild_pacts WHERE active AND (sender=?1 OR recipient=?1))`, gid).Scan(&s.Allied); err != nil {
		return 0, err
	}
	mail, err := change(exp, points, leader, &s, &q)
	if err != nil {
		return 0, err
	}
	if l := s.NewLot; l != nil {
		if _, err = tx.ExecContext(ctx, `INSERT INTO guild_lots(guild_id,tpl,name,quantity,opening,step,deadline) VALUES(?,?,?,?,?,?,?)`, gid, l.Tpl, l.Name, l.Count, l.Start, l.Step, l.Deadline); err != nil {
			return 0, err
		}
	}
	if _, err = tx.ExecContext(ctx, `INSERT OR REPLACE INTO guild_spent VALUES(?,?)`, id, q.Spent); err != nil {
		return 0, err
	}
	data, err := json.Marshal(q)
	if err != nil {
		return 0, err
	}
	if _, err = tx.ExecContext(ctx, `INSERT OR REPLACE INTO guild_quota VALUES(?,?,?)`, id, day, string(data)); err != nil {
		return 0, err
	}
	data, err = json.Marshal(s)
	if err != nil {
		return 0, err
	}
	if _, err = tx.ExecContext(ctx, `INSERT OR REPLACE INTO guild_supply VALUES(?,?)`, gid, string(data)); err != nil {
		return 0, err
	}
	var mid int64
	if mail != nil {
		data, err = json.Marshal(mail.Attachments)
		if err != nil {
			return 0, err
		}
		err = tx.QueryRowContext(ctx, `INSERT INTO mails(account_id,sender,title,body,attachments) VALUES(?,?,?,?,?) RETURNING id`, id, mail.Sender, mail.Title, mail.Body, string(data)).Scan(&mid)
		if err != nil {
			return 0, err
		}
	}
	return mid, tx.Commit()
}
