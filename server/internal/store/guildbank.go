package store

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"mirserver/internal/proto"
)

var ErrBankLimit = errors.New("盟库存量不足或容量已满")
var ErrBankPending = errors.New("已有待审申请，请先处理")

type BankRules struct {
	Capacity, GoldCap int
	Names             map[int]string
}

func bankRow(tx *sql.Tx, gid int64) (proto.GuildBank, error) {
	b := proto.GuildBank{Items: map[int]int{}, Entries: []proto.BankEntry{}}
	var raw string
	err := tx.QueryRow(`SELECT rev,gold,items FROM guild_bank WHERE gid=?`, gid).Scan(&b.Rev, &b.Gold, &raw)
	if errors.Is(err, sql.ErrNoRows) {
		return b, nil
	}
	if err == nil {
		err = json.Unmarshal([]byte(raw), &b.Items)
	}
	return b, err
}

const bankColumns = `id,owner,name,action,tpl,quantity,status,reviewer`

func bankEntry(row interface{ Scan(...any) error }) (v proto.BankEntry, err error) {
	err = row.Scan(&v.ID, &v.Owner, &v.Name, &v.Action, &v.Tpl, &v.Count, &v.Status, &v.Reviewer)
	return
}
func (s *SQLiteStore) GuildBank(ctx context.Context, gid int64) (proto.GuildBank, error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return proto.GuildBank{}, err
	}
	defer tx.Rollback()
	b, err := bankRow(tx, gid)
	if err != nil {
		return b, err
	}
	rows, err := tx.Query(`SELECT `+bankColumns+` FROM guild_requests WHERE gid=? AND (status='pending' OR id IN (SELECT id FROM guild_requests WHERE gid=? AND status!='pending' ORDER BY id DESC LIMIT 10)) ORDER BY status='pending' DESC,id DESC`, gid, gid)
	if err != nil {
		return b, err
	}
	defer rows.Close()
	for rows.Next() {
		v, err := bankEntry(rows)
		if err != nil {
			return b, err
		}
		b.Entries = append(b.Entries, v)
	}
	return b, rows.Err()
}

// Each unit consumes a space. Check at request AND decision; pending
// withdrawals do not lock the guild's assets. Deposits are immutable escrow.
func (r BankRules) transfer(b *proto.GuildBank, v proto.BankEntry, apply bool) error {
	n := v.Count
	if n <= 0 {
		return ErrBankLimit
	}
	if v.Action == "withdraw" {
		n = -n
	}
	if v.Tpl == 0 {
		if n < -b.Gold || (n > 0 && n > r.GoldCap-b.Gold) {
			return ErrBankLimit
		}
		if apply {
			b.Gold += n
		}
	} else {
		used := 0
		for _, count := range b.Items {
			used += count
		}
		if r.Names[v.Tpl] == "" || v.Count > 99 || n < -b.Items[v.Tpl] || (n > 0 && n > r.Capacity-used) {
			return ErrBankLimit
		}
		if apply {
			b.Items[v.Tpl] += n
			if b.Items[v.Tpl] == 0 {
				delete(b.Items, v.Tpl)
			}
		}
	}
	return nil
}

// stage debits a private world snapshot, never the live character. Approval
// references only the stored escrow, not a mutable/offline character document.
func (s *SQLiteStore) ChangeBank(ctx context.Context, id int64, q proto.GuildOp, r BankRules, stage func() (PlayerData, error)) ([]Mail, error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	gid := q.GuildID
	name, officer, err := guildActor(tx, gid, id)
	if err != nil {
		return nil, err
	}
	b, err := bankRow(tx, gid)
	if err != nil {
		return nil, err
	}
	if b.Rev != q.Rev {
		return nil, ErrGuildStale
	}
	var st Settlement
	switch q.Action {
	case "deposit", "withdraw":
		if !(q.Kind == "gold" && q.Tpl == 0 || q.Kind == "item" && q.Tpl > 0) {
			return nil, ErrGuildStale
		}
		v := proto.BankEntry{Action: q.Action, Tpl: q.Tpl, Count: q.Count}
		if err = r.transfer(&b, v, false); err != nil {
			return nil, err
		}
		var pending bool
		if err = tx.QueryRow(`SELECT EXISTS(SELECT 1 FROM guild_requests WHERE owner=? AND status='pending')`, id).Scan(&pending); err != nil {
			return nil, err
		}
		if pending {
			return nil, ErrBankPending
		}
		if q.Action == "deposit" {
			if stage == nil {
				return nil, ErrGuildStale
			}
			p, err := stage()
			if err != nil {
				return nil, err
			}
			if p.AccountID != id {
				return nil, ErrGuildStale
			}
			st.Player = &p
		}
		_, err = tx.Exec(`INSERT INTO guild_requests(gid,owner,name,action,tpl,quantity) VALUES(?,?,?,?,?,?)`, gid, id, name, q.Action, q.Tpl, q.Count)
	case "approve", "reject", "cancel":
		v, e := bankEntry(tx.QueryRow(`SELECT `+bankColumns+` FROM guild_requests WHERE id=? AND gid=? AND status='pending'`, q.Request, gid))
		if errors.Is(e, sql.ErrNoRows) {
			return nil, ErrGuildStale
		}
		if e != nil {
			return nil, e
		}
		if q.Action == "cancel" {
			if id != v.Owner {
				return nil, ErrGuildDenied
			}
		} else if !officer {
			return nil, ErrGuildDenied
		}
		if _, _, err = guildActor(tx, gid, v.Owner); err != nil {
			return nil, err
		}
		approved := q.Action == "approve"
		if approved {
			if err = r.transfer(&b, v, true); err != nil {
				return nil, err
			}
		}
		if approved == (v.Action == "withdraw") {
			a := MailAttachment{TplID: v.Tpl, Count: v.Count}
			if v.Tpl == 0 {
				a = MailAttachment{Gold: v.Count}
			}
			title := "盟库提取"
			if !approved {
				title = "盟库退还"
			}
			st.Mail = []MailDraft{{AccountID: v.Owner, Title: title, Body: "战盟仓库申请已处理", Attachments: []MailAttachment{a}}}
		}
		_, err = tx.Exec(`UPDATE guild_requests SET status=?,reviewer=?,decided=unixepoch() WHERE id=? AND status='pending'`, q.Action, id, v.ID)
	default:
		return nil, ErrGuildStale
	}
	if err != nil {
		return nil, err
	}
	raw, err := json.Marshal(b.Items)
	if err != nil {
		return nil, err
	}
	if _, err = tx.Exec(`INSERT OR REPLACE INTO guild_bank VALUES(?,?,?,?)`, gid, b.Rev+1, b.Gold, string(raw)); err != nil {
		return nil, err
	}
	return commitMarket(ctx, tx, st)
}
