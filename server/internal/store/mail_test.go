package store

import (
	"context"
	"errors"
	"path/filepath"
	"testing"
)

func TestMailClaimOnceInTransaction(t *testing.T) {
	ctx := context.Background()
	s := openTemp(t, filepath.Join(t.TempDir(), "mail.db"))
	defer s.Close()

	acc, err := s.Create(ctx, "mailer", "hash", 1)
	if err != nil {
		t.Fatal(err)
	}
	base := samplePlayer(acc.ID)
	if err := s.SavePlayer(ctx, base); err != nil {
		t.Fatal(err)
	}

	mail, err := s.InsertMail(ctx, MailDraft{
		AccountID: acc.ID,
		Sender:    "活动",
		Title:     "恶魔广场奖励",
		Body:      "背包已满，奖励已转入邮件。",
		Attachments: []MailAttachment{
			{TplID: 201, Count: 1},
			{TplID: 202, Count: 1},
		},
	})
	if err != nil || mail.ID == 0 {
		t.Fatalf("insert %+v %v", mail, err)
	}

	claimed := base
	claimed.Inventory = append(append([]InvSlot{}, base.Inventory...), InvSlot{Slot: 1, TplID: 201, Count: 1}, InvSlot{Slot: 2, TplID: 202, Count: 1})
	if err := s.ClaimWithPlayer(ctx, mail.ID, acc.ID, claimed); err != nil {
		t.Fatalf("first claim: %v", err)
	}
	loaded, err := s.LoadPlayer(ctx, acc.ID)
	if err != nil {
		t.Fatal(err)
	}
	if len(loaded.Inventory) != len(claimed.Inventory) {
		t.Fatalf("inventory after claim %+v", loaded.Inventory)
	}

	// Second claim must be rejected; player row must stay as after first claim.
	dupe := claimed
	dupe.Gold = 1
	if err := s.ClaimWithPlayer(ctx, mail.ID, acc.ID, dupe); !errors.Is(err, ErrAlreadyClaimed) {
		t.Fatalf("second claim: %v", err)
	}
	after, err := s.LoadPlayer(ctx, acc.ID)
	if err != nil {
		t.Fatal(err)
	}
	if after.Gold != claimed.Gold {
		t.Fatalf("player mutated on rejected claim: gold=%d", after.Gold)
	}

	list, err := s.ListMails(ctx, acc.ID, 10)
	if err != nil || len(list) != 1 || !list[0].IsClaimed || len(list[0].Attachments) != 2 {
		t.Fatalf("list %+v %v", list, err)
	}
	n, err := s.CountUnclaimed(ctx, acc.ID)
	if err != nil || n != 0 {
		t.Fatalf("unclaimed=%d err=%v", n, err)
	}
}

func TestMailClaimMissing(t *testing.T) {
	ctx := context.Background()
	s := openTemp(t, filepath.Join(t.TempDir(), "mail-miss.db"))
	defer s.Close()
	acc, err := s.Create(ctx, "nobody", "hash", 1)
	if err != nil {
		t.Fatal(err)
	}
	if err := s.SavePlayer(ctx, samplePlayer(acc.ID)); err != nil {
		t.Fatal(err)
	}
	if err := s.ClaimWithPlayer(ctx, 99, acc.ID, samplePlayer(acc.ID)); !errors.Is(err, ErrMailNotFound) {
		t.Fatalf("want not found, got %v", err)
	}
}

func TestMailMigrationVersion2(t *testing.T) {
	ctx := context.Background()
	path := filepath.Join(t.TempDir(), "mail-mig.db")
	s := openTemp(t, path)
	var version int
	if err := s.db.QueryRowContext(ctx, `PRAGMA user_version`).Scan(&version); err != nil {
		t.Fatal(err)
	}
	// G12 added version 2; later append-only migrations (G11 guilds = 3) raise the tip.
	if version != len(migrations) {
		t.Fatalf("user_version=%d, want tip %d", version, len(migrations))
	}
	if version < 2 {
		t.Fatalf("mail migration missing: user_version=%d", version)
	}
	_ = s.Close()
	// Reopen keeps schema and accepts inserts.
	s = openTemp(t, path)
	defer s.Close()
	acc, err := s.Create(ctx, "mig", "hash", 1)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := s.InsertMail(ctx, MailDraft{AccountID: acc.ID, Title: "hi"}); err != nil {
		t.Fatal(err)
	}
}
