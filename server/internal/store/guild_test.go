package store

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"path/filepath"
	"strings"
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

func TestGuildSupplyMailRollback(t *testing.T) {
	ctx := context.Background()
	db := openGuildDB(t)
	g, err := db.CreateGuild(ctx, GuildCreate{Name: "Sun", LeaderAccountID: 1})
	if err != nil {
		t.Fatal(err)
	}
	const day = "2026-12-31"
	if _, _, _, err := db.Donate(ctx, 1, g.ID, day, 2, 100); err != nil {
		t.Fatal(err)
	}
	if _, err := db.db.Exec(`CREATE TRIGGER reject_mail BEFORE INSERT ON mails BEGIN SELECT RAISE(ABORT, 'mail unavailable'); END`); err != nil {
		t.Fatal(err)
	}
	_, err = db.ChangeSupply(ctx, g.ID, 1, day, func(_, _ int, _ bool, s *GuildSupply, q *GuildQuota) (*MailDraft, error) {
		q.Spent += 30
		q.Bought[201]++
		return &MailDraft{Title: "物资", Attachments: []MailAttachment{{TplID: 201, Count: 1}}}, nil
	})
	if err == nil || !strings.Contains(err.Error(), "mail unavailable") {
		t.Fatalf("mail failure: %v", err)
	}
	_, quotas, err := db.GuildSupply(ctx, g.ID, day)
	if err != nil || len(quotas) != 1 || quotas[1].Spent != 0 || quotas[1].Bought[201] != 0 {
		t.Fatalf("rollback: %+v %v", quotas, err)
	}
}

func TestGuildDonate(t *testing.T) {
	ctx := context.Background()
	db := openGuildDB(t)
	g, err := db.CreateGuild(ctx, GuildCreate{Name: "Sun", LeaderAccountID: 1, LeaderName: "one"})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := db.AddMember(ctx, GuildAddMember{AccountID: 2, GuildID: g.ID, Name: "two", MaxMembers: 2}); err != nil {
		t.Fatal(err)
	}
	const today = "2026-12-31"
	if _, _, _, err := db.Donate(ctx, 1, g.ID+1, today, 2, 100); !errors.Is(err, ErrGuildMemberNotFound) {
		t.Fatalf("wrong guild: %v", err)
	}
	check := func(id int64, day string, gain, total, personal, count int) {
		t.Helper()
		x, p, n, err := db.Donate(ctx, id, g.ID, day, 2, gain)
		if err != nil || x != total || p != personal || n != count {
			t.Fatalf("donate account %d: got (%d,%d,%d,%v), want (%d,%d,%d,nil)", id, x, p, n, err, total, personal, count)
		}
	}
	check(1, today, 10, 10, 10, 1)
	check(1, today, 50, 60, 60, 2)
	if _, _, _, err := db.Donate(ctx, 1, g.ID, today, 2, 200); !errors.Is(err, ErrGuildDonateLimit) {
		t.Fatalf("over limit: %v", err)
	}
	check(2, today, 10, 70, 10, 1)
	check(1, "2027-01-01", 200, 270, 260, 1)
	m, err := db.GetMember(ctx, 1)
	if err != nil || m.DonateDay != "2027-01-01" || m.DonateCount != 1 || m.Contribution != 260 {
		t.Fatalf("member %+v: %v", m, err)
	}
}

func TestGuildMigrationV8ToV9(t *testing.T) {
	path := filepath.Join(t.TempDir(), "legacy.db")
	old, err := sql.Open("sqlite", path)
	if err != nil {
		t.Fatal(err)
	}
	defer old.Close()
	for _, step := range migrations[:8] {
		if _, err := old.Exec(step); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := old.Exec(`INSERT INTO guilds(id,name,leader_account_id) VALUES(7,'Sun',42);
		INSERT INTO guild_members(account_id,guild_id,role,name) VALUES(42,7,'leader','one');
		PRAGMA user_version = 8;`); err != nil {
		t.Fatal(err)
	}
	if err := old.Close(); err != nil {
		t.Fatal(err)
	}
	ctx := context.Background()
	db, err := OpenSQLite(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	var version int
	if err := db.db.QueryRow(`PRAGMA user_version`).Scan(&version); err != nil || version != len(migrations) || version < 9 {
		t.Fatalf("version %d: %v", version, err)
	}
	g, err := db.GetGuildByName(ctx, "Sun")
	if err != nil || g.ID != 7 || g.LeaderAccountID != 42 || g.Exp != 0 {
		t.Fatalf("legacy guild %+v: %v", g, err)
	}
	m, err := db.GetMember(ctx, 42)
	if err != nil || m.GuildID != 7 || m.Name != "one" || m.Role != GuildRoleLeader || m.DonateDay != "" || m.DonateCount != 0 || m.Contribution != 0 {
		t.Fatalf("legacy member %+v: %v", m, err)
	}
	if x, p, n, err := db.Donate(ctx, 42, 7, "2027-01-01", 3, 10); err != nil || x != 10 || p != 10 || n != 1 {
		t.Fatalf("first donation: %d %d %d %v", x, p, n, err)
	}
}
