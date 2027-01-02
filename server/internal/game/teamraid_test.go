package game

import (
	"context"
	"fmt"
	"testing"
	"time"

	"mirserver/internal/proto"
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
			e.Class = []int{1, 3, 2, 7}[i]
			team = append(team, e)
			d.seats[id] = nil
		}
		if w.launchDungeon(team[:3], true, now) == "" || w.launchDungeon(make([]*Entity, 11), true, now) == "" {
			return fmt.Errorf("raid size not enforced")
		}
		d.ends = now.Add(time.Duration(c.Seconds) * time.Second)
		w.nextWave()
		start := d.ends.Add(-120 * time.Second)
		e := team[0]
		e.HP, e.MaxHP = 1000, 1000
		for i, at := range []time.Time{start.Add(-time.Millisecond), start, start, start.Add(10 * time.Second)} {
			tickDungeon(w, at)
			if e.HP != []int{1000, 950, 950, 850}[i] {
				return fmt.Errorf("pulse %d: %d", i, e.HP)
			}
		}
		now = start.Add(11 * time.Second)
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
		if d.done || d.council == nil {
			return fmt.Errorf("no council")
		}
		council := d.council
		if !council.vote(ids[0], proto.DungeonRequest{Action: "roll", Check: council.check}, now) {
			return fmt.Errorf("roll")
		}
		tickDungeon(w, council.until.Add(-time.Nanosecond))
		if d.done {
			return fmt.Errorf("closed before deadline")
		}
		tickDungeon(w, council.until)
		if !d.done || council.winner != ids[0] || w.launchDungeon(team, true, now) == "" {
			return fmt.Errorf("clear did not bar re-entry")
		}
		for _, e := range team {
			w.raidReward(e, now) // replay settlement, not just endDungeon's done guard
			rows, err := db.ListMails(ctx, e.AccountID, 10)
			if err != nil || len(rows) != 1 || len(rows[0].Attachments) != 2 || rows[0].Attachments[0].Gold != c.Gold || rows[0].Attachments[1].TplID != c.Item {
				return fmt.Errorf("mail %+v %v", rows, err)
			}
			count := 1
			if e.AccountID == ids[0] {
				count++
			}
			if rows[0].Attachments[1].Count != count {
				return fmt.Errorf("wrong bonus %+v", rows)
			}
			monday := hallMonday(now).AddDate(0, 0, 7)
			if w.raidGate(e.AccountID, monday.Add(-time.Second)) == "" || w.raidGate(e.AccountID, monday) != "" {
				return fmt.Errorf("weekly boundary")
			}
		}
		return nil
	})
}
