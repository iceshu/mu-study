package store

import (
	"context"
	"testing"
	"time"
)

func TestContractRollbackAndOwners(t *testing.T) {
	ctx := context.Background()
	db, err := OpenSQLite(ctx, t.TempDir()+"/contracts.db")
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	for _, name := range []string{"poster", "target", "hunter"} {
		if _, err = db.Create(ctx, name, "test", 1); err != nil {
			t.Fatal(err)
		}
	}
	if _, err = db.Characters(1, "create", Character{Slot: 2, Class: 1, Name: "other"}, time.Unix(1, 0), time.Hour); err != nil {
		t.Fatal(err)
	}
	p := PlayerData{AccountID: 1, Gold: 1000}
	exec := func(q string) {
		t.Helper()
		if _, err := db.db.Exec(q); err != nil {
			t.Fatal(err)
		}
	}
	if err = db.ContractAction(p, "post", "other", 1000, 0, 1); err != ErrPvP {
		t.Fatal("same owner", err)
	}
	exec(`CREATE TRIGGER deny_debit BEFORE INSERT ON player_data BEGIN SELECT RAISE(ABORT,'test'); END`)
	if err = db.ContractAction(p, "post", "target", 1000, 0, 1); err == nil {
		t.Fatal("expected debit failure")
	}
	if rows, err := db.Contracts(3, 1); err != nil || len(rows) != 0 {
		t.Fatal("unfunded contract", rows, err)
	}
	exec(`DROP TRIGGER deny_debit`)
	if err = db.ContractAction(p, "post", "target", 1000, 0, 1); err != nil {
		t.Fatal(err)
	}
	if err = db.ContractAction(PlayerData{AccountID: 4}, "accept", "", 0, 1, 2); err != ErrPvP {
		t.Fatal("poster alt", err)
	}
	h := PlayerData{AccountID: 3}
	if err = db.ContractAction(h, "accept", "", 0, 1, 2); err != nil {
		t.Fatal(err)
	}
	if done, err := db.ContractKill(3, 2, 86401); err != nil || done {
		t.Fatal("late kill", err)
	}
	if done, err := db.ContractKill(3, 2, 86400); err != nil || !done {
		t.Fatal(err)
	}
	exec(`CREATE TRIGGER deny_mail BEFORE INSERT ON mails BEGIN SELECT RAISE(ABORT,'test'); END`)
	if err = db.ContractAction(h, "claim", "", 0, 1, 86400); err == nil {
		t.Fatal("expected mail failure")
	}
	if err = db.ExpireContracts(86401); err == nil {
		t.Fatal("expected expiry failure")
	}
	if rows, err := db.Contracts(3, 86400); err != nil || len(rows) != 1 || rows[0].State != "completed" {
		t.Fatal("lost escrow", rows, err)
	}
	exec(`DROP TRIGGER deny_mail`)
	for range 2 {
		if err = db.ExpireContracts(86401); err != nil {
			t.Fatal(err)
		}
	}
	if mails, err := db.ListMails(ctx, 3, 10); err != nil || len(mails) != 1 || mails[0].Attachments[0].Gold != 1000 {
		t.Fatal("auto payout", mails, err)
	}
}
