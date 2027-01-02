package store

import (
	"context"
	"testing"
)

func TestRaidCouncilConcurrentMail(t *testing.T) {
	ctx := context.Background()
	db, err := OpenSQLite(ctx, t.TempDir()+"/council.db")
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	a, err := db.Create(ctx, "winner", "hash", 1)
	if err != nil {
		t.Fatal(err)
	}
	m := MailDraft{AccountID: a.ID, Title: "raid", Sender: "test", Attachments: []MailAttachment{{Gold: 1}, {TplID: 201, Count: 2}}}
	results := make(chan int64, 16)
	for range cap(results) {
		go func() {
			id, err := db.RaidLoot("2026-12-28", "2026-12", m)
			if err != nil {
				t.Error(err)
			}
			results <- id
		}()
	}
	sent := 0
	for range cap(results) {
		if <-results > 0 {
			sent++
		}
	}
	rows, err := db.ListMails(ctx, a.ID, 10)
	if err != nil || sent != 1 || len(rows) != 1 || rows[0].Attachments[1].Count != 2 {
		t.Fatal(sent, rows, err)
	}
}

func TestRaidMailRollbackAndReset(t *testing.T) {
	ctx := context.Background()
	s, err := OpenSQLite(ctx, t.TempDir()+"/raid.db")
	if err != nil {
		t.Fatal(err)
	}
	defer s.Close()
	a, err := s.Create(ctx, "hero", "hash", 1)
	if err != nil {
		t.Fatal(err)
	}
	m := MailDraft{AccountID: a.ID, Title: "raid", Sender: "test", Attachments: []MailAttachment{{Gold: 1}}}
	const week = "2026-12-28"
	if _, err = s.db.Exec(`CREATE TRIGGER reject_mail BEFORE INSERT ON mails BEGIN SELECT RAISE(ABORT,'mail unavailable'); END`); err != nil {
		t.Fatal(err)
	}
	if _, err = s.RaidLoot(week, "2026-12", m); err == nil {
		t.Fatal("expected mail failure")
	}
	if locked, err := s.RaidLocked(a.ID, week); err != nil || locked {
		t.Fatal("failed mail consumed week", err)
	}
	if rows, err := s.RushBoard(RaidSeason, "2026-12", a.ID); err != nil || len(rows) != 0 {
		t.Fatal("failed mail scored", rows, err)
	}
	if _, err = s.db.Exec(`DROP TRIGGER reject_mail`); err != nil {
		t.Fatal(err)
	}
	for i, w := range []string{week, "2027-01-04", week} {
		id, err := s.RaidLoot(w, "", m)
		if err != nil || (id > 0) != (i < 2) {
			t.Fatal(w, id, err)
		}
	}
}
