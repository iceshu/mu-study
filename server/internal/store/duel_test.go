package store

import (
	"context"
	"testing"
)

func TestDuelRollbackSecondWrite(t *testing.T) {
	ctx := context.Background()
	db, err := OpenSQLite(ctx, t.TempDir()+"/duel.db")
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	player := func(name string) PlayerData {
		a, err := db.Create(ctx, name, "test", 1)
		if err != nil {
			t.Fatal(err)
		}
		p := PlayerData{AccountID: a.ID, Gold: 1000}
		if err := db.SavePlayer(ctx, p); err != nil {
			t.Fatal(err)
		}
		return p
	}
	winner, loser := player("winner"), player("loser")
	if _, err := db.db.Exec(`CREATE TRIGGER reject_loss BEFORE UPDATE ON player_data
		WHEN NEW.data LIKE '%duelLosses%' BEGIN SELECT RAISE(ABORT, 'forced failure'); END`); err != nil {
		t.Fatal(err)
	}
	winner.Gold, winner.DuelWins = 2000, 1
	loser.Gold, loser.DuelLosses = 0, 1
	if db.SaveDuel(winner, loser, "2026-12") == nil {
		t.Fatal("expected failed second write")
	}
	if _, err := db.db.Exec(`DROP TRIGGER reject_loss;
		CREATE TRIGGER reject_score BEFORE INSERT ON weekly_speed
		BEGIN SELECT RAISE(ABORT, 'forced score failure'); END`); err != nil {
		t.Fatal(err)
	}
	if db.SaveDuel(winner, loser, "2026-12") == nil {
		t.Fatal("expected failed season write")
	}
	for _, p := range []PlayerData{winner, loser} {
		got, err := db.LoadPlayer(ctx, p.AccountID)
		if err != nil || got.Gold != 1000 || got.DuelWins != 0 || got.DuelLosses != 0 {
			t.Fatal("partial settlement", err, got.Gold)
		}
	}
}
