package store

import (
	"context"
	"errors"
	"path/filepath"
	"reflect"
	"testing"
)

func openTemp(t *testing.T, path string) *SQLiteStore {
	t.Helper()
	s, err := OpenSQLite(context.Background(), path)
	if err != nil {
		t.Fatal(err)
	}
	return s
}

func samplePlayer(accountID int64) PlayerData {
	return PlayerData{
		Rebirth:   3,
		Mounts:    Mounts{Owned: 9, Equipped: 4},
		Sprites:   Sprites{Levels: [4]int{1, 0, 20, 4}, Active: 3},
		Tower:     TowerProgress{Best: 38, Day: "2026-01-02", Used: 2, Swept: true},
		AccountID: accountID, Name: "hero", Class: 2, Level: 31, Exp: 1234,
		Str: 30, Agi: 25, Vit: 40, Ene: 90, FreePoints: 5, HP: 300, MP: 410, Gold: 98765,
		X: 51, Y: 56, MapID: "devias",
		Inventory: []InvSlot{
			{Slot: 0, TplID: 201, Count: 7},
			{Slot: 3, TplID: 13, Count: 1, Level: 7, Exc: []string{"hpPct", "dmgRed"}},
		},
		Equipment:     []EquipSlot{{Slot: "wings", TplID: 402, Level: 2}, {Slot: "weapon", TplID: 9, Level: 9, Exc: []string{"excDmg"}}},
		SkillLevels:   map[int]int{201: 3, 202: 1},
		SkillExp:      map[int]int{202: 17},
		SkillPractice: map[int]int{202: 137}, SkillVariants: map[int]int{202: 2}, UltimateReadyMS: 1730000000123,
		Quests: map[int]QuestProgress{1: {Kills: map[int]int{1: 4}}, 2: {Done: true}},
	}
}

// Both stores must behave the same: the server runs on SQLite, tests on memory.
func TestStoresAgree(t *testing.T) {
	stores := map[string]AccountStore{
		"memory": NewMemory(),
		"sqlite": openTemp(t, filepath.Join(t.TempDir(), "mir.db")),
	}
	ctx := context.Background()
	for name, s := range stores {
		t.Run(name, func(t *testing.T) {
			acc, err := s.Create(ctx, "alice", "hash-a", 3)
			if err != nil || acc.ID == 0 || acc.ClassID != 3 {
				t.Fatalf("create %+v %v", acc, err)
			}
			if _, err := s.Create(ctx, "alice", "other", 1); !errors.Is(err, ErrExists) {
				t.Fatalf("duplicate: %v", err)
			}
			got, err := s.GetByUsername(ctx, "alice")
			if err != nil || got != acc {
				t.Fatalf("get %+v %v, want %+v", got, err, acc)
			}
			if _, err := s.GetByUsername(ctx, "bob"); !errors.Is(err, ErrNotFound) {
				t.Fatalf("missing account: %v", err)
			}
			if _, err := s.LoadPlayer(ctx, acc.ID); !errors.Is(err, ErrNotFound) {
				t.Fatalf("missing player: %v", err)
			}
			if err := s.SavePlayer(ctx, PlayerData{Name: "nobody"}); err == nil {
				t.Fatal("saved a player without an account")
			}

			want := samplePlayer(acc.ID)
			if err := s.SavePlayer(ctx, want); err != nil {
				t.Fatal(err)
			}
			loaded, err := s.LoadPlayer(ctx, acc.ID)
			if err != nil || !reflect.DeepEqual(loaded, want) {
				t.Fatalf("load %+v %v\nwant %+v", loaded, err, want)
			}
			// A later save replaces the whole document.
			want.Level, want.Inventory, want.Quests = 32, nil, nil
			if err := s.SavePlayer(ctx, want); err != nil {
				t.Fatal(err)
			}
			if loaded, _ := s.LoadPlayer(ctx, acc.ID); !reflect.DeepEqual(loaded, want) {
				t.Fatalf("overwrite %+v\nwant %+v", loaded, want)
			}
		})
	}
}

func TestSQLiteReopenKeepsData(t *testing.T) {
	ctx := context.Background()
	path := filepath.Join(t.TempDir(), "nested", "mir.db")
	s := openTemp(t, path)
	acc, err := s.Create(ctx, "alice", "hash-a", 1)
	if err != nil {
		t.Fatal(err)
	}
	want := samplePlayer(acc.ID)
	if err := s.SavePlayer(ctx, want); err != nil {
		t.Fatal(err)
	}
	if err := s.Close(); err != nil {
		t.Fatal(err)
	}

	s = openTemp(t, path)
	defer s.Close()
	got, err := s.GetByUsername(ctx, "alice")
	if err != nil || got != acc {
		t.Fatalf("account after reopen %+v %v", got, err)
	}
	if loaded, err := s.LoadPlayer(ctx, acc.ID); err != nil || !reflect.DeepEqual(loaded, want) {
		t.Fatalf("player after reopen %+v %v", loaded, err)
	}
	// Ids keep counting up; a new account never takes over an old character.
	bob, err := s.Create(ctx, "bob", "hash-b", 1)
	if err != nil || bob.ID <= acc.ID {
		t.Fatalf("bob %+v %v", bob, err)
	}
}

func TestSQLiteRefusesNewerSchema(t *testing.T) {
	ctx := context.Background()
	path := filepath.Join(t.TempDir(), "mir.db")
	s := openTemp(t, path)
	if _, err := s.db.ExecContext(ctx, `PRAGMA user_version = 99`); err != nil {
		t.Fatal(err)
	}
	_ = s.Close()
	if s, err := OpenSQLite(ctx, path); err == nil {
		_ = s.Close()
		t.Fatal("opened a database written by a newer server")
	}
}
