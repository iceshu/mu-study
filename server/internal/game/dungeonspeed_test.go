package game

import (
	"context"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestDungeonSpeedRanking(t *testing.T) {
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, filepath.Join(t.TempDir(), "speed.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	c := loadTestContent(t)
	w := &World{players: db, content: c, log: discardLog()}
	r := &Realm{players: db, content: c, log: discardLog()}
	monday := time.Date(2027, 1, 4, 0, 0, 0, 0, shanghai).UTC()
	now := monday.Add(-time.Minute)
	var ids []int64
	for _, name := range []string{"Alpha", "Bravo", "Charlie", "Delta"} {
		p, err := db.Create(ctx, name, "hash", 1)
		if err != nil {
			t.Fatal(err)
		}
		ids = append(ids, p.ID)
	}
	clear := func(ms int, a, b int) {
		w.dungeon = &dungeonRun{cfg: c.Dungeon, ends: now.Add(time.Duration(c.Dungeon.Seconds)*time.Second - time.Duration(ms)*time.Millisecond), seats: map[int64]*Entity{ids[a]: nil, ids[b]: {AccountID: ids[b]}}}
		w.recordDungeonSpeed(now)
	}
	clear(37000, 3, 2)
	clear(24005, 2, 0)
	clear(30102, 1, 3)
	clear(40000, 0, 1)
	w.dungeon.raid = &TeamRaidConfig{}
	w.recordDungeonSpeed(now.Add(-39 * time.Second))
	w.dungeon.raid = nil
	w.dungeon.couple = [2]int64{ids[0], ids[1]}
	w.recordDungeonSpeed(now.Add(-39 * time.Second))
	board := w.dungeonSpeedBoard(ids[3], now)
	top := board["top"].([]store.RushPlace)
	if board["week"] != "2026-12-28" || len(top) != 3 || top[0].Name != "Alpha" || top[1].Name != "Charlie" || top[1].MS != 24005 || top[2].Name != "Bravo" || top[2].MS != 30102 || board["me"].(store.RushPlace).Rank != 4 {
		t.Fatal(board)
	}
	if err := db.RecordRush(store.BossRush, "2026-12-28", 1, ids[3]); err != nil {
		t.Fatal(err)
	}
	r.settleDungeonSpeed(monday)
	clear(1, 1, 3)
	r.settleDungeonSpeed(monday)
	if len(w.dungeonSpeedBoard(ids[0], now)["top"].([]store.RushPlace)) != 0 || len(w.rushBoard(ids[3], now)["top"].([]store.RushPlace)) != 1 {
		t.Fatal("week fence or event isolation")
	}
	now = monday
	clear(32000, 1, 3)
	if w.dungeonSpeedBoard(ids[3], now)["me"].(store.RushPlace).Rank != 2 {
		t.Fatal("cross-week clear")
	}
	for i, gold := range []int{60000, 20000, 40000, 0} {
		mails, err := db.ListMails(ctx, ids[i], 10)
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
