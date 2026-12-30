package game

import (
	"context"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestSeasonBossLadderAndRewards(t *testing.T) {
	ctx := context.Background()
	path := filepath.Join(t.TempDir(), "boss.db")
	db, err := store.OpenSQLite(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	c := loadTestContent(t)
	a := c.SeasonBoss
	end := time.Date(2027, 1, 1, 0, 0, 0, 0, shanghai).UTC()
	now := end.Add(-1)
	const month = "2026-12"
	var ids []int64
	for i, name := range []string{"Alpha", "Bravo", "Charlie", "Delta"} {
		p, err := db.Create(ctx, name, "hash", 1)
		if err != nil {
			t.Fatal(err)
		}
		ids = append(ids, p.ID)
		for used, damage := range []int{200, []int{500, 700, 500, 450}[i], 100} {
			if _, ok, err := db.SeasonBoss(month, p.ID, used, damage); err != nil || !ok {
				t.Fatal(ok, err)
			}
		}
	}
	e := &Entity{AccountID: ids[3], Matk: 1000}
	info := seasonBossRequest{Action: "info"}
	board := a.play(db, e, info, now)
	top := board["top"].([]store.BossPlace)
	if len(top) != 3 || top[0].Damage != 700 || top[1].ID != ids[0] || board["me"].(store.BossPlace).Rank != 4 {
		t.Fatal(board)
	}
	for _, used := range []int{0, 1, 4, a.Limit, -1} {
		s := a.play(db, e, seasonBossRequest{"strike", month, used}, now)
		if s["me"].(store.BossPlace).Used != 3 {
			t.Fatal(s)
		}
	}
	r := &Realm{players: db, content: c, log: discardLog()}
	r.settleSeasonBoss(now)
	if mails, err := db.ListMails(ctx, ids[1], 10); err != nil || len(mails) != 0 {
		t.Fatal(mails, err)
	}
	s := a.play(db, e, seasonBossRequest{"strike", month, 3}, end)
	if s["me"].(store.BossPlace).Used != 0 {
		t.Fatal(s)
	}
	s = a.play(db, e, seasonBossRequest{"strike", "2027-01", 0}, end)
	me := s["me"].(store.BossPlace)
	if me.Damage < 1100 || me.Damage > 1650 || me.Used != 1 {
		t.Fatal(s)
	}
	db.Close()
	db, err = store.OpenSQLite(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	r.players = db
	r.settleSeasonBoss(end)
	if _, ok, err := db.SeasonBoss(month, ids[3], 0, 9999); err != nil || ok {
		t.Fatal(ok, err)
	}
	r.settleSeasonBoss(end.Add(time.Hour))
	for i, g := range []int{30000, 50000, 15000, 0} {
		mails, err := db.ListMails(ctx, ids[i], 10)
		if err != nil {
			t.Fatal(err)
		}
		if g == 0 && len(mails) == 0 {
			continue
		}
		if len(mails) != 1 || len(mails[0].Attachments) != 1 || mails[0].Attachments[0].Gold != g {
			t.Fatal(i, mails)
		}
	}
	if s := a.play(db, e, info, end); s["me"].(store.BossPlace) != me {
		t.Fatal(s)
	}
}
