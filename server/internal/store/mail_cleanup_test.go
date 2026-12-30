package store

import (
	"context"
	"errors"
	"path/filepath"
	"testing"
)

func TestMailDeleteReadAndExpiry(t *testing.T) {
	ctx := context.Background()
	s := openTemp(t, filepath.Join(t.TempDir(), "cleanup.db"))
	defer s.Close()
	a, err := s.Create(ctx, "first", "hash", 1)
	if err != nil {
		t.Fatal(err)
	}
	b, err := s.Create(ctx, "second", "hash", 1)
	if err != nil {
		t.Fatal(err)
	}
	put := func(id int64, atts ...MailAttachment) int64 {
		m, err := s.InsertMail(ctx, MailDraft{AccountID: id, Title: "letter", Attachments: atts})
		if err != nil {
			t.Fatal(err)
		}
		return m.ID
	}
	gift := MailAttachment{Gold: 5}
	old := put(a.ID)
	fresh := put(a.ID)
	read := put(a.ID)
	claimed := put(a.ID, gift)
	pending := put(a.ID, gift)
	other := put(b.ID)
	if _, err := s.db.Exec(`UPDATE mails SET is_read=1,is_claimed=(id=?) WHERE id IN (?,?,?,?)`, claimed, read, claimed, pending, other); err != nil {
		t.Fatal(err)
	}
	if _, err := s.db.Exec(`UPDATE mails SET created_at=datetime('now','-31 days') WHERE id!=?`, fresh); err != nil {
		t.Fatal(err)
	}
	if n, err := s.CleanupMail(ctx, a.ID, 0, true); err != nil || n != 2 {
		t.Fatalf("deleted %d: %v", n, err)
	}
	if n, err := s.CleanupMail(ctx, a.ID, 0, false); err != nil || n != 0 {
		t.Fatalf("disabled %d: %v", n, err)
	}
	if n, err := s.CleanupMail(ctx, a.ID, 30, false); err != nil || n != 1 {
		t.Fatalf("expired %d: %v", n, err)
	}
	for _, id := range []int64{old, read, claimed} {
		if _, err := s.GetMail(ctx, id, a.ID); !errors.Is(err, ErrMailNotFound) {
			t.Fatalf("not deleted %d", id)
		}
	}
	for id, owner := range map[int64]int64{fresh: a.ID, pending: a.ID, other: b.ID} {
		if _, err := s.GetMail(ctx, id, owner); err != nil {
			t.Fatal(err)
		}
	}
	if n, err := s.UnreadMail(ctx, a.ID); err != nil || n != 1 {
		t.Fatalf("unread %d: %v", n, err)
	}
	if err := s.ClaimMailsWithPlayer(ctx, []int64{pending, other}, a.ID, samplePlayer(a.ID)); !errors.Is(err, ErrMailNotFound) {
		t.Fatal(err)
	}
	if m, err := s.GetMail(ctx, pending, a.ID); err != nil || m.IsClaimed {
		t.Fatal("failed batch not rolled back")
	}
}
