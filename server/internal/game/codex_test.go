package game

import (
	"context"
	"encoding/json"
	"os"
	"path/filepath"
	"sync/atomic"
	"testing"
	"time"

	"mirserver/internal/store"
)

func codexWorld(t *testing.T) *World {
	t.Helper()
	w := newWorld("lorencia", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	return w
}
func TestCodexTracking(t *testing.T) {
	w := codexWorld(t)
	e := &Entity{ID: 1, Kind: "player", Level: 1, Class: 1}
	w.recompute(e, true)
	now := time.Unix(1780000000, 0)
	for i := range 2 {
		mob := &Entity{ID: int64(i + 2), Kind: "monster", TplID: 1}
		w.killMonster(mob, e, now.Add(time.Duration(i)*time.Minute))
		w.killMonster(mob, e, now)
	}
	if k := e.codex.Monsters[1]; k.Count != 2 || k.First != now.Unix() {
		t.Fatal(k)
	}
	if !w.addItem(e, Item{TplID: 101, Count: 1}) || !consumeOne(e, 101) || !e.codex.Items[101] {
		t.Fatal("item history lost")
	}
	staged := *e
	if !w.addItem(&staged, Item{TplID: 102, Count: 1}) || e.codex.Items[102] {
		t.Fatal("uncommitted item leaked")
	}
	e.visit("noria")
	e.visit("noria")
	snapshot := w.snapshotPlayer(e)
	e.recordKill(1, now)
	if snapshot.Codex.Monsters[1].Count != 2 || !snapshot.Codex.Maps["noria"] {
		t.Fatal(snapshot.Codex)
	}
}
func TestCodexRetroactive(t *testing.T) {
	w := codexWorld(t)
	data := store.PlayerData{Level: 10, Class: 1, MapID: "devias",
		Inventory: []store.InvSlot{{TplID: 101, Count: 1}},
		Equipment: []store.EquipSlot{{Slot: "weapon", TplID: 2, Exc: []string{"gem:8101"}}},
		Quests:    map[int]store.QuestProgress{1: {Kills: map[int]int{1: 7}}, 2: {Kills: map[int]int{1: 5}}},
	}
	data.Achievements.CastleWon = true
	data.Achievements.SquareBest = 12
	data.Achievements.Unlocked = 1
	data.Achievements.Kills = 1000
	e := &Entity{}
	w.applyPlayerData(e, data)
	w.backfillCodex(e)
	var rows [4][]codexEntry
	total, pages := w.content.Codex.progress(e, &rows)
	if total != 8 || !e.codex.Items[8101] || pages != 0 || rows[0][0].Count != 7 || rows[0][0].First != 0 || !e.codex.Maps["devias"] || rows[3][0].Count != 1 {
		t.Fatal(total, pages, e.codex)
	}
}
func TestCodexMilestonesAndCap(t *testing.T) {
	w := codexWorld(t)
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, filepath.Join(t.TempDir(), "codex.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	acc, err := db.Create(ctx, "collector", "fixture", 1)
	if err != nil {
		t.Fatal(err)
	}
	e := &Entity{ID: 1, AccountID: acc.ID, Class: 1, Level: 1, Name: "collector", Kind: "player"}
	w.recompute(e, true)
	base := e.Def
	for i := 1; i <= 8; i++ {
		e.recordKill(i, time.Now())
	}
	w.grantCodex(e)
	if e.Def != base+1 || e.Gold != 0 {
		t.Fatal(e.Def, e.Gold)
	}
	for i := 9; i <= 80; i++ {
		e.recordKill(i, time.Now())
	}
	w.players = failingBagStore{store.NewMemory()}
	w.grantCodex(e)
	if e.codex.Rewards != 0 || e.Gold != 0 || e.ach.PendingGems != 0 || e.Def != base+1 {
		t.Fatal("grant escaped failed save")
	}
	w.players = db
	w.grantCodex(e)
	w.grantCodex(e)
	if e.Gold != 10500 || e.ach.PendingGems != 3 || e.Def != base+8 || w.equipTitle(e, codexTitle) != "" {
		t.Fatal(e.Gold, e.ach, e.Def)
	}
	w.grantAchievements(e)
	if bagCount(e, tplBless) != 3 || e.ach.PendingGems != 0 {
		t.Fatal("gem delivery")
	}
	data, err := db.LoadPlayer(ctx, acc.ID)
	if err != nil {
		t.Fatal(err)
	}
	other := &Entity{AccountID: acc.ID}
	w.applyPlayerData(other, data)
	w.grantCodex(other)
	if other.Gold != e.Gold || other.Def != e.Def || other.codex.Rewards != 7 || w.title(other.ach).ID != codexTitle {
		t.Fatal("duplicate or lost rewards after reload")
	}
}

// Optional full wire fixture for the Xvfb client verification.
func TestCodexSnapshot(t *testing.T) {
	w := codexWorld(t)
	e := &Entity{Class: 1, Level: 10}
	for i := 1; i <= 23; i++ {
		if i != 6 && i != 8 {
			for n := 0; n < 32-i; n++ {
				e.recordKill(i, time.Unix(1780000000+int64(i*86400), 0))
			}
		}
	}
	for i := 1; i <= 12; i++ {
		if i != 4 && i != 7 {
			e.collectItem(i)
		}
	}
	e.visit("lorencia")
	e.visit("noria")
	e.visit("devias")
	e.ach.Unlocked = 1
	w.grantCodex(e)
	w.grantAchievements(e)
	b, err := json.Marshal(w.codexState(e))
	if err != nil {
		t.Fatal(err)
	}
	if path := os.Getenv("CODEX_FIXTURE"); path != "" {
		if err := os.WriteFile(path, b, 0600); err != nil {
			t.Fatal(err)
		}
	}
}
