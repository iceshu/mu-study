package store

import (
	"context"
	"testing"
)

func TestRaidBossLockoutsAreIndependentAndWeekly(t *testing.T) {
	s, err := OpenSQLite(context.Background(), t.TempDir()+"/raid.db")
	if err != nil {
		t.Fatal(err)
	}
	defer s.Close()
	a, err := s.Create(context.Background(), "raidhero", "hash", 1)
	if err != nil {
		t.Fatal(err)
	}
	if err := s.ClearRaidBoss(a.ID, "tier1", "iron", "2026-01-05", 1); err != nil {
		t.Fatal(err)
	}
	locked, err := s.RaidBossLocked(a.ID, "tier1", "iron", "2026-01-05")
	if err != nil || !locked {
		t.Fatalf("iron lockout=%v err=%v", locked, err)
	}
	other, err := s.RaidBossLocked(a.ID, "tier1", "blood", "2026-01-05")
	if err != nil || other {
		t.Fatalf("independent boss locked=%v err=%v", other, err)
	}
	if next, _ := s.RaidBossLocked(a.ID, "tier1", "iron", "2026-01-12"); next {
		t.Fatal("week rollover retained lockout")
	}
	if err := s.ClearRaidBoss(a.ID, "tier1", "iron", "2026-01-05", 2); err != nil {
		t.Fatal(err)
	}
	rows, err := s.RaidBossLockouts(a.ID, "tier1", "2026-01-05")
	if err != nil || len(rows) != 1 || rows[0].ClearedAt != 1 {
		t.Fatalf("idempotency rows=%+v err=%v", rows, err)
	}
}
