package store

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
)

const pvpMigration = `CREATE TABLE IF NOT EXISTS contracts(
 id INTEGER PRIMARY KEY AUTOINCREMENT, poster INTEGER NOT NULL REFERENCES characters(id), target INTEGER NOT NULL REFERENCES characters(id), hunter INTEGER REFERENCES characters(id),
 gold INTEGER NOT NULL CHECK(gold>0), expires INTEGER NOT NULL, state TEXT NOT NULL DEFAULT 'available');
 CREATE UNIQUE INDEX IF NOT EXISTS contract_target ON contracts(target) WHERE state IN ('available','accepted','completed');
 CREATE INDEX IF NOT EXISTS contract_expiry ON contracts(expires);
 CREATE TABLE IF NOT EXISTS duel_cups(start INTEGER PRIMARY KEY, data TEXT NOT NULL, finished INTEGER NOT NULL);
 CREATE INDEX IF NOT EXISTS cup_due ON duel_cups(finished,start);
 CREATE TABLE IF NOT EXISTS cup_entries(day TEXT NOT NULL, owner INTEGER NOT NULL, start INTEGER NOT NULL, PRIMARY KEY(day,owner));`

var ErrPvP = errors.New("invalid or stale pvp action")

func prize(tx *sql.Tx, id int64, title string, gold int) error {
	b, err := json.Marshal([]MailAttachment{{Gold: gold}})
	if err != nil {
		return err
	}
	_, err = tx.Exec(`INSERT INTO mails(account_id,title,body,attachments) VALUES(?,?,?,?)`, id, title, "请查收金币", string(b))
	return err
}

// An unclaimed successful hunt pays the hunter, never the poster. The same
// transaction retires the contract, even when both parties are offline.
func (s *SQLiteStore) ExpireContracts(now int64) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	rows, err := tx.Query(`SELECT poster,hunter,gold,state FROM contracts WHERE expires<=? AND state!='claimed'`, now)
	if err != nil {
		return err
	}
	defer rows.Close()
	for rows.Next() {
		var id int64
		var hunter sql.NullInt64
		var gold int
		var state string
		if err = rows.Scan(&id, &hunter, &gold, &state); err != nil {
			return err
		}
		title := "野外悬赏 · 到期退还"
		if state == "completed" {
			id = hunter.Int64
			title = "野外悬赏 · 自动领奖"
		}
		if err = prize(tx, id, title, gold); err != nil {
			return err
		}
	}
	if err = rows.Err(); err != nil {
		return err
	}
	if _, err = tx.Exec(`DELETE FROM contracts WHERE expires<=?`, now); err != nil {
		return err
	}
	return tx.Commit()
}

type Contract struct {
	ID      int64  `json:"id"`
	Target  string `json:"target"`
	Poster  string `json:"poster"`
	Hunter  string `json:"hunter"`
	Gold    int    `json:"gold"`
	Seconds int64  `json:"seconds"`
	State   string `json:"state"`
	Action  string `json:"action"`
}

func (s *SQLiteStore) Contracts(id, now int64) ([]Contract, error) {
	rows, err := s.db.Query(`SELECT b.id,t.username,p.username,coalesce(h.username,''),b.gold,b.expires-?,b.state,
 CASE WHEN b.state='completed' AND b.hunter=m.id THEN 'claim'
 WHEN b.state='available' AND m.owner NOT IN(p.owner,t.owner) AND t.delete_at=0 THEN 'accept' ELSE '' END
 FROM contracts b JOIN characters p ON p.id=b.poster JOIN characters t ON t.id=b.target LEFT JOIN characters h ON h.id=b.hunter JOIN characters m ON m.id=?
 WHERE b.expires>? AND (b.state='available' OR m.id IN (b.poster,b.hunter,b.target))
 ORDER BY CASE WHEN b.hunter=m.id AND b.state!='claimed' THEN 0 WHEN b.poster=m.id THEN 1 WHEN b.state='available' THEN 2 ELSE 3 END,b.id DESC`, now, id, now)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	list := []Contract{}
	for rows.Next() {
		var c Contract
		if err = rows.Scan(&c.ID, &c.Target, &c.Poster, &c.Hunter, &c.Gold, &c.Seconds, &c.State, &c.Action); err != nil {
			return nil, err
		}
		list = append(list, c)
	}
	return list, rows.Err()
}

// p is the world-owned post-debit snapshot. Claims use inbox escrow so bag
// capacity and gold caps are handled by the normal mail claim transaction.
func (s *SQLiteStore) ContractAction(p PlayerData, action, target string, gold int, id, now int64) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	var res sql.Result
	switch action {
	case "post":
		if p.Gold < 0 || gold < 1000 || gold > 100000 {
			return ErrPvP
		}
		res, err = tx.Exec(`INSERT OR IGNORE INTO contracts(poster,target,gold,expires)
 SELECT m.id,t.id,?,? FROM characters m JOIN characters t ON t.username=? WHERE m.id=? AND t.owner!=m.owner AND t.slot IS NOT NULL AND t.delete_at=0
 AND NOT EXISTS(SELECT 1 FROM contracts WHERE poster=m.id AND (state!='claimed' OR target=t.id))`, gold, now+86400, target, p.AccountID)
	case "accept":
		res, err = tx.Exec(`UPDATE contracts SET hunter=?,state='accepted' WHERE id=? AND state='available' AND expires>?
 AND (SELECT owner FROM characters WHERE id=?) NOT IN (SELECT owner FROM characters WHERE id IN (poster,target))
 AND EXISTS(SELECT 1 FROM characters WHERE id=target AND delete_at=0 AND slot IS NOT NULL)
 AND NOT EXISTS(SELECT 1 FROM contracts WHERE hunter=? AND state IN ('accepted','completed'))`, p.AccountID, id, now, p.AccountID, p.AccountID)
	case "claim":
		res, err = tx.Exec(`UPDATE contracts SET state='claimed' WHERE id=? AND hunter=? AND state='completed' AND expires>?`, id, p.AccountID, now)
	default:
		return ErrPvP
	}
	if err != nil {
		return err
	}
	if n, _ := res.RowsAffected(); n != 1 {
		return ErrPvP
	}
	if action == "post" {
		err = savePlayerTx(context.Background(), tx, p)
	} else if action == "claim" {
		if err = tx.QueryRow(`SELECT gold FROM contracts WHERE id=?`, id).Scan(&gold); err == nil {
			err = prize(tx, p.AccountID, "野外悬赏 · 追猎成功", gold)
		}
	}
	if err != nil {
		return err
	}
	return tx.Commit()
}

func (s *SQLiteStore) ContractKill(hunter, target, now int64) (bool, error) {
	res, err := s.db.Exec(`UPDATE contracts SET state='completed' WHERE hunter=? AND target=? AND state='accepted' AND expires>?`, hunter, target, now)
	if err != nil {
		return false, err
	}
	n, err := res.RowsAffected()
	return n == 1, err
}
