//go:build ignore

// mail_flow_check exercises the G12 mail store end-to-end against a temp DB:
// insert → claim once → reject duplicate. Run from server/:
//
//	go run tools/mail_flow_check.go
package main

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"

	"mirserver/internal/store"
)

func main() {
	if err := run(); err != nil {
		fmt.Fprintf(os.Stderr, "FAIL: %v\n", err)
		os.Exit(1)
	}
	fmt.Println("PASS: mail insert + claim-once + reject-duplicate")
}

func run() error {
	ctx := context.Background()
	dir, err := os.MkdirTemp("", "mail-flow-*")
	if err != nil {
		return err
	}
	defer os.RemoveAll(dir)
	db, err := store.OpenSQLite(ctx, filepath.Join(dir, "t.db"))
	if err != nil {
		return err
	}
	defer db.Close()

	acc, err := db.Create(ctx, "flow", "hash", 1)
	if err != nil {
		return err
	}
	base := store.PlayerData{
		AccountID: acc.ID, Name: "flow", Class: 1, Level: 10, HP: 50, MP: 20,
		MapID: "lorencia", X: 1, Y: 1,
	}
	if err := db.SavePlayer(ctx, base); err != nil {
		return err
	}
	mail, err := db.InsertMail(ctx, store.MailDraft{
		AccountID: acc.ID, Sender: "系统", Title: "恶魔广场奖励",
		Body: "背包已满，奖励已转入邮件。",
		Attachments: []store.MailAttachment{{TplID: 201, Count: 1}, {TplID: 202, Count: 1}},
	})
	if err != nil {
		return fmt.Errorf("insert: %w", err)
	}
	fmt.Printf("mail id=%d attachments=%d\n", mail.ID, len(mail.Attachments))

	claimed := base
	claimed.Inventory = []store.InvSlot{
		{Slot: 0, TplID: 201, Count: 1},
		{Slot: 1, TplID: 202, Count: 1},
	}
	if err := db.ClaimWithPlayer(ctx, mail.ID, acc.ID, claimed); err != nil {
		return fmt.Errorf("first claim: %w", err)
	}
	loaded, err := db.LoadPlayer(ctx, acc.ID)
	if err != nil {
		return err
	}
	if len(loaded.Inventory) != 2 {
		return fmt.Errorf("inventory after claim: %+v", loaded.Inventory)
	}
	dupe := claimed
	dupe.Gold = 999
	if err := db.ClaimWithPlayer(ctx, mail.ID, acc.ID, dupe); !errors.Is(err, store.ErrAlreadyClaimed) {
		return fmt.Errorf("second claim want ErrAlreadyClaimed, got %v", err)
	}
	after, err := db.LoadPlayer(ctx, acc.ID)
	if err != nil {
		return err
	}
	if after.Gold != 0 {
		return fmt.Errorf("rejected claim mutated gold=%d", after.Gold)
	}
	n, err := db.CountUnclaimed(ctx, acc.ID)
	if err != nil || n != 0 {
		return fmt.Errorf("unclaimed=%d err=%v", n, err)
	}
	return nil
}
