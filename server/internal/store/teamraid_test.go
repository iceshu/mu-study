package store

import (
	"context"
	"testing"
)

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
