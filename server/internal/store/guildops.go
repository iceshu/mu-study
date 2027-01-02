package store

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"mirserver/internal/proto"
)

const guildOpsMigration = `
CREATE TABLE guild_summons(gid INTEGER PRIMARY KEY REFERENCES guilds(id) ON DELETE CASCADE, deadline INTEGER NOT NULL, data TEXT NOT NULL);
CREATE INDEX guild_summon_due ON guild_summons(deadline) WHERE deadline>0;
CREATE TABLE guild_bank(gid INTEGER PRIMARY KEY REFERENCES guilds(id) ON DELETE CASCADE, rev INTEGER NOT NULL, gold INTEGER NOT NULL CHECK(gold>=0), items TEXT NOT NULL);
CREATE TABLE guild_requests(id INTEGER PRIMARY KEY AUTOINCREMENT, gid INTEGER NOT NULL, owner INTEGER NOT NULL, name TEXT NOT NULL, action TEXT NOT NULL, tpl INTEGER NOT NULL, quantity INTEGER NOT NULL CHECK(quantity>0), status TEXT NOT NULL DEFAULT 'pending', reviewer INTEGER NOT NULL DEFAULT 0, created INTEGER NOT NULL DEFAULT(unixepoch()), decided INTEGER);
CREATE UNIQUE INDEX guild_one_pending ON guild_requests(owner) WHERE status='pending';
CREATE INDEX guild_history ON guild_requests(gid,status,id);
CREATE TRIGGER guild_escrow_hold BEFORE DELETE ON guild_members WHEN EXISTS(SELECT 1 FROM guild_requests WHERE owner=OLD.account_id AND status='pending') BEGIN SELECT RAISE(ABORT,'请先处理盟库申请'); END;
CREATE TRIGGER guild_assets_hold BEFORE DELETE ON guilds WHEN EXISTS(SELECT 1 FROM guild_bank WHERE gid=OLD.id AND (gold>0 OR items!='{}')) OR EXISTS(SELECT 1 FROM guild_summons WHERE gid=OLD.id AND deadline>0) BEGIN SELECT RAISE(ABORT,'请先清空盟库并结束召唤'); END;`

// Rules and reward are frozen for the life of a summoned encounter.
type Encounter struct {
	proto.Summon
	Deadline, Ready int64
	Tpl, Base, Cap  int
	Next            map[int64]int64
}

func encounter(row *sql.Row) (v Encounter, err error) {
	var raw string
	err = row.Scan(&raw)
	if errors.Is(err, sql.ErrNoRows) {
		return v, nil
	}
	if err == nil {
		err = json.Unmarshal([]byte(raw), &v)
	}
	return
}
func (s *SQLiteStore) Encounter(ctx context.Context, gid int64) (Encounter, error) {
	return encounter(s.db.QueryRowContext(ctx, `SELECT data FROM guild_summons WHERE gid=?`, gid))
}

func guildActor(tx *sql.Tx, gid, id int64) (name string, officer bool, err error) {
	var role string
	err = tx.QueryRow(`SELECT name,role FROM guild_members WHERE guild_id=? AND account_id=?`, gid, id).Scan(&name, &role)
	if errors.Is(err, sql.ErrNoRows) {
		err = ErrGuildMemberNotFound
	}
	return name, role == GuildRoleLeader || role == GuildRoleOfficer, err
}

var ErrGuildStale = errors.New("战盟状态已更新，请刷新")
var ErrGuildDenied = errors.New("需要盟主或副盟主权限")
var ErrGuildFunds = errors.New("战盟资金不足")

// An expiry scan and a killing hit use the same transaction and payout fence.
func (s *SQLiteStore) ExpireEncounter(ctx context.Context, now int64) (int64, []Mail, error) {
	var gid int64
	err := s.db.QueryRowContext(ctx, `SELECT gid FROM guild_summons WHERE deadline>0 AND deadline<=? ORDER BY deadline LIMIT 1`, now).Scan(&gid)
	if errors.Is(err, sql.ErrNoRows) {
		return 0, nil, nil
	}
	if err != nil {
		return 0, nil, err
	}
	sent, err := s.changeEncounter(ctx, gid, 0, now, 0, nil, 0)
	if errors.Is(err, ErrGuildStale) {
		return 0, nil, nil
	}
	return gid, sent, err
}

func (s *SQLiteStore) FightEncounter(ctx context.Context, gid, id, now, rev int64, start *Encounter, power int) ([]Mail, error) {
	if id <= 0 {
		return nil, ErrGuildMemberNotFound
	}
	return s.changeEncounter(ctx, gid, id, now, rev, start, power)
}
func (s *SQLiteStore) changeEncounter(ctx context.Context, gid, id, now, rev int64, start *Encounter, power int) ([]Mail, error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	v, err := encounter(tx.QueryRow(`SELECT data FROM guild_summons WHERE gid=?`, gid))
	if err != nil {
		return nil, err
	}
	if id == 0 {
		if v.Deadline == 0 || now < v.Deadline {
			return nil, ErrGuildStale
		}
		v.Status = "expired"
	} else {
		_, officer, err := guildActor(tx, gid, id)
		if err != nil {
			return nil, err
		}
		if rev != v.Rev {
			return nil, ErrGuildStale
		}
		if start != nil {
			if !officer {
				return nil, ErrGuildDenied
			}
			if v.Deadline != 0 || now < v.Ready || start.Cost <= 0 || start.Deadline <= now {
				return nil, ErrGuildStale
			}
			var exp int
			if err = tx.QueryRow(`SELECT exp FROM guilds WHERE id=?`, gid).Scan(&exp); err != nil {
				return nil, err
			}
			supply, err := supplyRow(tx.QueryRow(`SELECT data FROM guild_supply WHERE guild_id=?`, gid))
			if err != nil {
				return nil, err
			}
			if exp+supply.RaidFunds-supply.Used < start.Cost {
				return nil, ErrGuildFunds
			}
			supply.Used += start.Cost
			raw, err := json.Marshal(supply)
			if err != nil {
				return nil, err
			}
			if _, err = tx.Exec(`INSERT OR REPLACE INTO guild_supply VALUES(?,?)`, gid, string(raw)); err != nil {
				return nil, err
			}
			v = *start
			v.Rev = rev
			v.Status = "active"
			v.Left = v.HP
			v.Damage = map[int64]int{}
			v.Next = map[int64]int64{}
		} else {
			if now >= v.Deadline || now < v.Next[id] {
				return nil, ErrGuildStale
			}
			hit := min(v.Left, v.Cap, v.Base+max(0, power))
			v.Left -= hit
			v.Damage[id] += hit
			v.Next[id] = now + 2
			if v.Left == 0 {
				v.Status = "killed"
			}
		}
	}
	var st Settlement
	if v.Status != "active" {
		v.Deadline = 0
		for member, damage := range v.Damage {
			if damage < v.Minimum {
				continue
			}
			// Only members still in this guild at settlement qualify.
			if _, _, err := guildActor(tx, gid, member); errors.Is(err, ErrGuildMemberNotFound) {
				continue
			} else if err != nil {
				return nil, err
			}
			n := damage / v.Minimum
			if v.Status == "killed" {
				n++
			}
			st.Mail = append(st.Mail, MailDraft{AccountID: member, Title: "战盟召唤", Body: fmt.Sprintf("%s · 贡献 %d", v.Name, damage), Attachments: []MailAttachment{{TplID: v.Tpl, Count: n}}})
		}
	}
	v.Rev++
	raw, err := json.Marshal(v)
	if err != nil {
		return nil, err
	}
	if _, err = tx.Exec(`INSERT OR REPLACE INTO guild_summons VALUES(?,?,?)`, gid, v.Deadline, string(raw)); err != nil {
		return nil, err
	}
	return commitMarket(ctx, tx, st)
}
