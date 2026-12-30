package game

import (
	"context"
	"fmt"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestTeamRaidPhasesLockAndMail(t *testing.T) {
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, t.TempDir()+"/raid.db")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { db.Close() })
	var ids []int64
	for i := 0; i < 4; i++ {
		a, err := db.Create(ctx, fmt.Sprintf("hero%d", i), "hash", 1)
		if err != nil {
			t.Fatal(err)
		}
		ids = append(ids, a.ID)
	}
	r := eventRealmWithMail(t, db)
	arena, err := r.CreateInstance(kindDevilSquare, nil)
	if err != nil {
		t.Fatal(err)
	}
	callWorld(t, arena, func(w *World) error {
		now := time.Now()
		c := w.content.TeamRaid
		if len(c.Forms) != 3 {
			return fmt.Errorf("missing raid config")
		}
		d := &dungeonRun{cfg: c.dungeon(), raid: &c, size: 4, average: 30, seats: map[int64]*Entity{}, ends: now.Add(time.Minute)}
		w.dungeon = d
		w.OnKill = dungeonKill
		var team []*Entity
		for i, id := range ids {
			e := eventPlayer(w, fmt.Sprintf("hero%d", i), 20+i, 7)
			e.AccountID = id
			team = append(team, e)
			d.seats[id] = nil
		}
		if w.launchDungeon(team[:3], true, now) == "" || w.launchDungeon(make([]*Entity, 9), true, now) == "" {
			return fmt.Errorf("raid size not enforced")
		}
		w.nextWave()
		w.killPlayer(team[1], nil, now)
		delete(w.entities, team[3].ID)
		w.disconnectDungeon(team[3])
		hp, atk := 0, 0
		for i := range c.Forms {
			boss := firstMonster(w, c.Mob)
			if d.wave != i+1 || d.remaining != 1 || boss == nil || boss.MaxHP <= hp || boss.Atk <= atk {
				return fmt.Errorf("form %d scaling or spawn", i)
			}
			hp, atk = boss.MaxHP, boss.Atk
			if w.raidGate(ids[0], now) != "" {
				return fmt.Errorf("locked before clear")
			}
			w.killMonster(boss, team[0], now)
			tickDungeon(w, now)
			if team[1].Dead || team[0].Exp != 0 {
				return fmt.Errorf("revive or partial rewards")
			}
		}
		if !d.done || w.launchDungeon(team, true, now) == "" {
			return fmt.Errorf("clear did not bar re-entry")
		}
		for _, e := range team {
			w.raidReward(e, now) // replay settlement, not just endDungeon's done guard
			rows, err := db.ListMails(ctx, e.AccountID, 10)
			if err != nil || len(rows) != 1 || len(rows[0].Attachments) != 2 || rows[0].Attachments[0].Gold != c.Gold || rows[0].Attachments[1].TplID != c.Item {
				return fmt.Errorf("mail %+v %v", rows, err)
			}
			monday := hallMonday(now).AddDate(0, 0, 7)
			if w.raidGate(e.AccountID, monday.Add(-time.Second)) == "" || w.raidGate(e.AccountID, monday) != "" {
				return fmt.Errorf("weekly boundary")
			}
		}
		return nil
	})
}
