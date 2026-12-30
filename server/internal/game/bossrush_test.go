package game

import (
	"context"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestBossRushFastestAndSettlement(t *testing.T) {
	ctx := context.Background()
	path := filepath.Join(t.TempDir(), "rush.db")
	db, err := store.OpenSQLite(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	c := loadTestContent(t)
	w := &World{players: db, content: c, log: discardLog()}
	end := time.Date(2027, 1, 4, 0, 0, 0, 0, shanghai).UTC()
	now := end.Add(-time.Minute)
	var heroes []*Entity
	for _, name := range []string{"Alpha", "Bravo", "Charlie", "Delta"} {
		p, err := db.Create(ctx, name, "hash", 1)
		if err != nil {
			t.Fatal(err)
		}
		heroes = append(heroes, &Entity{Kind: "player", AccountID: p.ID})
	}
	mob := &Entity{Kind: "monster", TplID: c.BossRush.Target, MaxHP: 100}
	kill := func(first, last int, ms int) {
		mob.HP = 100
		w.rushHit(heroes[first], mob, 40, now)
		mob.HP = 60
		w.rushHit(heroes[last], mob, 60, now.Add(time.Duration(ms)*time.Millisecond))
	}
	kill(0, 1, 1)
	if len(w.rushBoard(heroes[1].AccountID, now)["top"].([]store.RushPlace)) != 0 {
		t.Fatal("shared kill counted")
	}
	for i, ms := range []int{5000, 6000, 5000, 7000} {
		kill(i, i, ms)
	}
	kill(1, 1, 2103)
	kill(1, 1, 4500)
	board := w.rushBoard(heroes[3].AccountID, now)
	top := board["top"].([]store.RushPlace)
	if board["week"] != "2026-12-28" || len(top) != 3 || top[0].MS != 2103 || top[0].Name != "Bravo" || top[1].Name != "Alpha" || board["me"].(store.RushPlace).Rank != 4 {
		t.Fatal(board)
	}
	r := &Realm{players: db, content: c, log: discardLog()}
	r.settleRush(now)
	if mails, err := db.ListMails(ctx, heroes[1].AccountID, 10); err != nil || len(mails) != 0 {
		t.Fatal(mails, err)
	}
	if err := db.Close(); err != nil {
		t.Fatal(err)
	}
	db, err = store.OpenSQLite(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	r.players, w.players = db, db
	w.rushHit(heroes[3], &Entity{HP: 100, MaxHP: 100}, 100, end)
	r.settleRush(end)
	kill(3, 3, 1) // late event cannot reopen the previous week
	r.settleRush(end.Add(time.Hour))
	if me := w.rushBoard(heroes[3].AccountID, end)["me"].(store.RushPlace); me.Rank != 1 || me.MS != 1 {
		t.Fatal(me)
	}
	for i, gold := range []int{30000, 50000, 15000, 0} {
		mails, err := db.ListMails(ctx, heroes[i].AccountID, 10)
		if err != nil {
			t.Fatal(err)
		}
		if gold == 0 && len(mails) == 0 {
			continue
		}
		if len(mails) != 1 || len(mails[0].Attachments) != 1 || mails[0].Attachments[0].Gold != gold {
			t.Fatal(i, mails)
		}
	}
}
