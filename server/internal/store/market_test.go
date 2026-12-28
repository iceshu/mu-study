package store

import (
	"context"
	"path/filepath"
	"testing"
	"time"
)

// Simulate failures after escrow has already been written/deleted, not
// just validation failures before a transaction starts.
func TestMarketTransactionRollback(t *testing.T) {
	ctx := context.Background()
	s, err := OpenSQLite(ctx, filepath.Join(t.TempDir(), "rollback.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer s.Close()
	acc, err := s.Create(ctx, "owner", "hash", 1)
	if err != nil {
		t.Fatal(err)
	}
	p := PlayerData{AccountID: acc.ID, Name: "owner", Gold: 300}
	item := MailAttachment{TplID: 2, Count: 1}
	l := Listing{Price: 100, Item: item, Expires: time.Now().Unix() + 3600}
	exec := func(sql string) {
		t.Helper()
		if _, err := s.db.ExecContext(ctx, sql); err != nil {
			t.Fatal(err)
		}
	}
	exec(`CREATE TRIGGER fail BEFORE INSERT ON player_data BEGIN SELECT RAISE(ABORT,'no space'); END`)
	if err = s.ListMarket(ctx, l, 10, p); err == nil {
		t.Fatal("unexpected listing")
	}
	exec(`DROP TRIGGER fail`)
	if err = s.ListMarket(ctx, l, 10, p); err != nil {
		t.Fatal(err)
	}
	rows, err := s.Browse(ctx, acc.ID, "", "", "", 0)
	if err != nil || len(rows) != 1 {
		t.Fatal(rows, err)
	}
	exec(`CREATE TRIGGER fail BEFORE INSERT ON mails WHEN NEW.title='second' BEGIN SELECT RAISE(ABORT,'no space'); END`)
	p.Gold = 200
	_, err = s.Settle(ctx, rows[0].ID, false, func(Listing) (Settlement, error) {
		return Settlement{Player: &p, Mail: []MailDraft{
			{AccountID: acc.ID, Title: "first", Attachments: []MailAttachment{{Gold: 95}}},
			{AccountID: acc.ID, Title: "second", Attachments: []MailAttachment{item}},
		}}, nil
	})
	if err == nil {
		t.Fatal("unexpected settlement")
	}
	saved, err := s.LoadPlayer(ctx, acc.ID)
	if err != nil || saved.Gold != 300 {
		t.Fatal(saved, err)
	}
	rows, err = s.Browse(ctx, acc.ID, "", "", "", 0)
	if err != nil || len(rows) != 1 {
		t.Fatal(rows, err)
	}
	mails, err := s.ListMails(ctx, acc.ID, 50)
	if err != nil || len(mails) != 0 {
		t.Fatal(mails, err)
	}
}
