package game

import (
	"context"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestWorldRaidContributionAndTiers(t *testing.T) {
	var c Content
	if err := c.loadWorldRaid("../../configs/worldraid.yaml"); err != nil {
		t.Fatal(err)
	}
	a := c.WorldRaid
	a.HP = 1150
	a.Limit = 2
	a.Tiers = a.Tiers[:3]
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, filepath.Join(t.TempDir(), "raid.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	player := func(name string) *Entity {
		p, err := db.Create(ctx, name, "hash", 1)
		if err != nil {
			t.Fatal(err)
		}
		return &Entity{AccountID: p.ID, Matk: 750}
	}
	x, y := player("Alpha"), player("Bravo")
	now := time.Date(2026, 1, 4, 23, 59, 0, 0, shanghai)
	q := raidRequest{"strike", "2025-12-29", 0}
	check := func(e *Entity, hp, damage, used, tier, mails int) {
		t.Helper()
		s, sent := a.play(db, e, q, now)
		if s["hp"] != hp || s["damage"] != damage || s["used"] != used || s["tier"] != tier || len(sent) != mails {
			t.Fatalf("state=%v sent=%v", s, sent)
		}
	}
	x.Dead = true
	check(x, 1150, 0, 0, 0, 0)
	x.Dead = false
	check(x, 650, 500, 1, 2, 2)
	check(x, 650, 500, 1, 2, 0)
	q.Used = 1
	check(x, 150, 1000, 2, 3, 1)
	q.Used = 2
	check(x, 150, 1000, 2, 3, 0)
	q.Used = 0
	check(y, 0, 150, 1, 1, 1)
	q.Used = 1
	check(y, 0, 150, 1, 1, 0)
	ms, err := db.ListMails(ctx, x.AccountID, 10)
	if err != nil || len(ms) != 3 {
		t.Fatal(ms, err)
	}
	total := 0
	for _, m := range ms {
		total += m.Attachments[0].Gold
	}
	if total != 10500 {
		t.Fatal(total)
	}
	now = now.Add(time.Minute)
	q.Used = 0
	check(x, 1150, 0, 0, 0, 0)
	q.Week = "2026-01-05"
	check(x, 650, 500, 1, 2, 2)
}
