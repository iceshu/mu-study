package store

import (
	"context"
	"errors"
	"path/filepath"
	"testing"

	"mirserver/internal/proto"
)

func opsDB(t *testing.T) (*SQLiteStore, string, int64, int64, int64) {
	t.Helper()
	ctx := context.Background()
	path := filepath.Join(t.TempDir(), "ops.db")
	db, err := OpenSQLite(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { db.Close() })
	a, err := db.Create(ctx, "chief", "h", 1)
	if err != nil {
		t.Fatal(err)
	}
	b, err := db.Create(ctx, "mate", "h", 1)
	if err != nil {
		t.Fatal(err)
	}
	g, err := db.CreateGuild(ctx, GuildCreate{Name: "Sun", LeaderAccountID: a.ID, LeaderName: "chief"})
	if err != nil {
		t.Fatal(err)
	}
	if _, err = db.AddMember(ctx, GuildAddMember{GuildID: g.ID, AccountID: b.ID, Name: "mate", MaxMembers: 10}); err != nil {
		t.Fatal(err)
	}
	return db, path, g.ID, a.ID, b.ID
}

func TestGuildEncounterSettlement(t *testing.T) {
	db, path, g, a, b := opsDB(t)
	ctx := context.Background()
	start := Encounter{Summon: proto.Summon{HP: 250, Cost: 20, Minimum: 100}, Deadline: 200, Ready: 300, Base: 50, Cap: 200, Tpl: 204}
	fight := func(id, now, rev int64, v *Encounter, power int, want error) {
		t.Helper()
		_, err := db.FightEncounter(ctx, g, id, now, rev, v, power)
		if !errors.Is(err, want) {
			t.Fatalf("rev %d got %v want %v", rev, err, want)
		}
	}
	fight(b, 100, 0, &start, 0, ErrGuildDenied)
	fight(a, 100, 0, &start, 0, ErrGuildFunds)
	if _, _, _, err := db.Donate(ctx, a, g, "today", 1, 100); err != nil {
		t.Fatal(err)
	}
	if err := db.SetOfficer(ctx, g, a, b, true); err != nil {
		t.Fatal(err)
	}
	fight(b, 100, 0, &start, 0, nil)
	fight(b, 100, 0, &start, 0, ErrGuildStale)
	fight(999, 101, 1, nil, 10, ErrGuildMemberNotFound)
	fight(b, 101, 1, nil, 0, nil)
	fight(b, 102, 2, nil, 0, ErrGuildStale)
	if _, err := db.db.Exec(`CREATE TRIGGER bad BEFORE INSERT ON mails BEGIN SELECT RAISE(ABORT,'failed delivery'); END`); err != nil {
		t.Fatal(err)
	}
	if _, err := db.FightEncounter(ctx, g, a, 103, 2, nil, 999); err == nil {
		t.Fatal("mail failure must roll back killing hit")
	}
	if _, err := db.db.Exec(`DROP TRIGGER bad`); err != nil {
		t.Fatal(err)
	}
	db.Close()
	var err error
	db, err = OpenSQLite(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	if v, err := db.Encounter(ctx, g); err != nil || v.Left != 200 || v.Rev != 2 {
		t.Fatal(v, err)
	}
	fight(a, 103, 2, nil, 999, nil)
	fight(a, 103, 2, nil, 999, ErrGuildStale)
	fight(a, 104, 3, &start, 0, ErrGuildStale)
	if s, _, err := db.GuildSupply(ctx, g, "today"); err != nil || s.Used != 20 {
		t.Fatal(s, err)
	}
	if m, err := db.ListMails(ctx, a, 10); err != nil || len(m) != 1 || m[0].Attachments[0].Count != 3 {
		t.Fatal(m, err)
	}
	if m, err := db.ListMails(ctx, b, 10); err != nil || len(m) != 0 {
		t.Fatal(m, err)
	}
	start.Deadline = 400
	start.Ready = 500
	fight(a, 300, 3, &start, 0, nil)
	fight(b, 301, 4, nil, 50, nil)
	fight(a, 400, 5, nil, 100, ErrGuildStale)
	if gid, sent, err := db.ExpireEncounter(ctx, 400); err != nil || gid != g || len(sent) != 1 || sent[0].AccountID != b {
		t.Fatal(gid, sent, err)
	}
	if gid, _, err := db.ExpireEncounter(ctx, 401); err != nil || gid != 0 {
		t.Fatal(gid, err)
	}
	if m, err := db.ListMails(ctx, b, 10); err != nil || len(m) != 1 || m[0].Attachments[0].Count != 1 {
		t.Fatal(m, err)
	}
}

func TestGuildBankEscrow(t *testing.T) {
	db, path, g, a, b := opsDB(t)
	ctx := context.Background()
	r := BankRules{GoldCap: 100, Capacity: 3, Names: map[int]string{201: "jewel"}}
	q := proto.GuildOp{GuildID: g, Action: "deposit", Kind: "item", Tpl: 201, Count: 3}
	stage := func() (PlayerData, error) { return PlayerData{AccountID: b, Gold: 10}, nil }
	change := func(id int64, want error) {
		t.Helper()
		_, err := db.ChangeBank(ctx, id, q, r, stage)
		if !errors.Is(err, want) {
			t.Fatalf("%+v got %v want %v", q, err, want)
		}
	}
	change(999, ErrGuildMemberNotFound)
	change(b, nil)
	change(b, ErrGuildStale)
	q.Rev++
	change(b, ErrBankPending)
	if err := db.RemoveMember(ctx, b, g); err == nil {
		t.Fatal("escaped escrow")
	}
	db.Close()
	var err error
	db, err = OpenSQLite(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	bank := func() proto.GuildBank {
		t.Helper()
		v, err := db.GuildBank(ctx, g)
		if err != nil {
			t.Fatal(err)
		}
		return v
	}
	if p, err := db.LoadPlayer(ctx, b); err != nil || p.Gold != 10 {
		t.Fatal(p.Gold, err)
	}
	q.Request = bank().Entries[0].ID
	q.Action = "approve"
	change(b, ErrGuildDenied)
	change(a, nil)
	change(a, ErrGuildStale)
	q.Rev++
	change(a, ErrGuildStale)
	if bank().Items[201] != 3 || bank().Entries[0].Reviewer != a {
		t.Fatal(bank())
	}
	if err := db.DisbandGuild(ctx, g, a); err == nil {
		t.Fatal("lost assets")
	}
	q.Action = "deposit"
	change(b, ErrBankLimit)
	q.Action = "withdraw"
	q.Count = 4
	change(b, ErrBankLimit)
	q.Count = 3
	change(b, nil)
	q.Rev++
	q.Request = bank().Entries[0].ID
	q.Action = "approve"
	if _, err = db.db.Exec(`CREATE TRIGGER bad BEFORE INSERT ON mails BEGIN SELECT RAISE(ABORT,'failed delivery'); END`); err != nil {
		t.Fatal(err)
	}
	if _, err = db.ChangeBank(ctx, a, q, r, nil); err == nil || bank().Items[201] != 3 || bank().Rev != 3 {
		t.Fatal(err, bank())
	}
	if _, err = db.db.Exec(`DROP TRIGGER bad`); err != nil {
		t.Fatal(err)
	}
	done := make(chan error, 2)
	for range 2 {
		go func() { _, e := db.ChangeBank(ctx, a, q, r, nil); done <- e }()
	}
	x, y := <-done, <-done
	if (x == nil) == (y == nil) || len(bank().Items) != 0 {
		t.Fatal(x, y, bank())
	}
	if m, err := db.ListMails(ctx, b, 10); err != nil || len(m) != 1 || m[0].Attachments[0].Count != 3 {
		t.Fatal(m, err)
	}
	q = proto.GuildOp{GuildID: g, Rev: 4, Action: "deposit", Kind: "gold", Count: 100}
	change(b, nil)
	q.Rev++
	q.Request = bank().Entries[0].ID
	q.Action = "reject"
	change(a, nil)
	change(a, ErrGuildStale)
	if m, err := db.ListMails(ctx, b, 10); err != nil || len(m) != 2 || m[0].Attachments[0].Gold != 100 || bank().Gold != 0 {
		t.Fatal(m, err)
	}
	q.Rev++
	q.Action = "deposit"
	change(b, nil)
	q.Rev++
	q.Request = bank().Entries[0].ID
	q.Action = "approve"
	change(a, nil)
	if bank().Gold != 100 {
		t.Fatal(bank())
	}
	q.Rev++
	q.Action = "withdraw"
	change(b, nil)
	q.Rev++
	q.Request = bank().Entries[0].ID
	q.Action = "approve"
	change(a, nil)
	if bank().Gold != 0 {
		t.Fatal(bank())
	}
}
