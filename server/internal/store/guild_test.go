package store

import (
	"context"
	"errors"
	"fmt"
	"path/filepath"
	"testing"
)

func openGuildDB(t *testing.T) *SQLiteStore {
	t.Helper()
	s, err := OpenSQLite(context.Background(), filepath.Join(t.TempDir(), "guild.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = s.Close() })
	var version int
	if err := s.db.QueryRow(`PRAGMA user_version`).Scan(&version); err != nil {
		t.Fatal(err)
	}
	if version != len(migrations) || version < 3 {
		t.Fatalf("schema version %d, want %d", version, len(migrations))
	}
	return s
}

func TestGuildCreateDuplicateAndMembers(t *testing.T) {
	ctx := context.Background()
	db := openGuildDB(t)
	a, err := db.Create(ctx, "leader", "h", 1)
	if err != nil {
		t.Fatal(err)
	}
	b, err := db.Create(ctx, "mate", "h", 1)
	if err != nil {
		t.Fatal(err)
	}
	g, err := db.CreateGuild(ctx, GuildCreate{
		Name: "苍穹", LeaderAccountID: a.ID, LeaderName: "leader", LeaderClass: 1, LeaderLevel: 100,
	})
	if err != nil || g.ID == 0 || g.Name != "苍穹" {
		t.Fatalf("create %+v err=%v", g, err)
	}
	if _, err := db.CreateGuild(ctx, GuildCreate{
		Name: "苍穹", LeaderAccountID: b.ID, LeaderName: "mate", LeaderClass: 1, LeaderLevel: 100,
	}); !errors.Is(err, ErrGuildExists) {
		t.Fatalf("dup name: %v", err)
	}
	if _, err := db.AddMember(ctx, GuildAddMember{
		AccountID: b.ID, GuildID: g.ID, Name: "mate", Class: 2, Level: 80, MaxMembers: 50,
	}); err != nil {
		t.Fatal(err)
	}
	n, err := db.CountMembers(ctx, g.ID)
	if err != nil || n != 2 {
		t.Fatalf("count=%d err=%v", n, err)
	}
	members, err := db.ListMembers(ctx, g.ID)
	if err != nil || len(members) != 2 {
		t.Fatalf("list=%v err=%v", members, err)
	}
}

func TestGuildFullAndOfflinePersist(t *testing.T) {
	ctx := context.Background()
	db := openGuildDB(t)
	lead, err := db.Create(ctx, "L", "h", 1)
	if err != nil {
		t.Fatal(err)
	}
	g, err := db.CreateGuild(ctx, GuildCreate{
		Name: "满员盟", LeaderAccountID: lead.ID, LeaderName: "L", LeaderClass: 1, LeaderLevel: 120,
	})
	if err != nil {
		t.Fatal(err)
	}
	const cap = 3
	for i := 1; i < cap; i++ {
		acc, err := db.Create(ctx, fmt.Sprintf("m%d", i), "h", 1)
		if err != nil {
			t.Fatal(err)
		}
		if _, err := db.AddMember(ctx, GuildAddMember{
			AccountID: acc.ID, GuildID: g.ID, Name: "m", Class: 1, Level: 50, MaxMembers: cap,
		}); err != nil {
			t.Fatalf("add %d: %v", i, err)
		}
	}
	extra, err := db.Create(ctx, "extra", "h", 1)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := db.AddMember(ctx, GuildAddMember{
		AccountID: extra.ID, GuildID: g.ID, Name: "extra", Class: 1, Level: 50, MaxMembers: cap,
	}); !errors.Is(err, ErrGuildFull) {
		t.Fatalf("want full, got %v", err)
	}
	// Touch keeps the row; removing the account session is a game-layer concern.
	if err := db.TouchMember(ctx, lead.ID, "L", 1, 121); err != nil {
		t.Fatal(err)
	}
	m, err := db.GetMember(ctx, lead.ID)
	if err != nil || m.GuildID != g.ID || m.Level != 121 {
		t.Fatalf("offline member %+v err=%v", m, err)
	}
}

func TestGuildTransferAndDisband(t *testing.T) {
	ctx := context.Background()
	db := openGuildDB(t)
	a, _ := db.Create(ctx, "a", "h", 1)
	b, _ := db.Create(ctx, "b", "h", 1)
	g, err := db.CreateGuild(ctx, GuildCreate{
		Name: "转交", LeaderAccountID: a.ID, LeaderName: "a", LeaderClass: 1, LeaderLevel: 100,
	})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := db.AddMember(ctx, GuildAddMember{
		AccountID: b.ID, GuildID: g.ID, Name: "b", Class: 1, Level: 90, MaxMembers: 50,
	}); err != nil {
		t.Fatal(err)
	}
	if err := db.TransferLeader(ctx, g.ID, a.ID, b.ID); err != nil {
		t.Fatal(err)
	}
	g2, err := db.GetGuild(ctx, g.ID)
	if err != nil || g2.LeaderAccountID != b.ID {
		t.Fatalf("leader %+v err=%v", g2, err)
	}
	if err := db.DisbandGuild(ctx, g.ID, b.ID); err != nil {
		t.Fatal(err)
	}
	if _, err := db.GetGuild(ctx, g.ID); !errors.Is(err, ErrGuildNotFound) {
		t.Fatalf("disbanded guild: %v", err)
	}
	if _, err := db.GetMember(ctx, a.ID); !errors.Is(err, ErrGuildMemberNotFound) {
		t.Fatalf("member after disband: %v", err)
	}
}
