package game

import (
	"context"
	"encoding/json"
	"fmt"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func contestFixture(t *testing.T) *ContestConfig {
	t.Helper()
	d, err := LoadBossContest(filepath.Join(moduleRoot(t), "configs/worldboss.yaml"))
	if err != nil {
		t.Fatal(err)
	}
	return d
}

func TestContestShanghaiSchedule(t *testing.T) {
	d := contestFixture(t)
	first := time.Date(2026, 1, 31, 4, 30, 0, 0, time.UTC)
	second := first.Add(8 * time.Hour)
	for _, tc := range []struct{ at, open, next time.Time }{
		{first.Add(-time.Millisecond), time.Time{}, first}, {first, first, second}, {first.Add(30 * time.Minute), time.Time{}, second}, {second, second, first.Add(24 * time.Hour)}, {second.Add(time.Hour), time.Time{}, first.Add(24 * time.Hour)},
	} {
		o, n := d.window(tc.at)
		if n != tc.next.UnixMilli() || tc.open.IsZero() && o != 0 || !tc.open.IsZero() && o != tc.open.UnixMilli() {
			t.Fatalf("%s: %d %d", tc.at, o, n)
		}
	}
}

func TestContestRewardThresholdTiers(t *testing.T) {
	d := contestFixture(t)
	res := contestResult{Killer: 12}
	for i := 1; i <= 13; i++ {
		res.Players = append(res.Players, contender{ID: int64(i), Damage: d.MinDamage + min(0, 11-i)})
	}
	grants := d.mails(res)
	if len(grants) != 12 {
		t.Fatal(len(grants))
	}
	for rank, gold := range map[int]int{1: 50000, 2: 30000, 3: 30000, 4: 15000, 10: 15000, 11: 5000, 12: 10000} {
		a := grants[rank-1].Attachments
		if a[len(a)-1].Gold != gold {
			t.Fatalf("rank %d %+v", rank, a)
		}
	}
	res.Killer = 0
	if len(d.mails(res)) != 0 {
		t.Fatal("timeout granted prizes")
	}
}

func TestContestCombatAndMail(t *testing.T) {
	d := contestFixture(t)
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, filepath.Join(t.TempDir(), "contest.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { db.Close() })
	var players []*Entity
	for i, name := range []string{"first", "second", "last"} {
		a, err := db.Create(ctx, name, "hash", 1)
		if err != nil {
			t.Fatal(err)
		}
		p := &Entity{ID: int64(80000 + i), AccountID: a.ID, Name: name, X: d.X, Y: d.Y}
		initPlayer(p)
		players = append(players, p)
	}
	guild, err := db.CreateGuild(ctx, store.GuildCreate{Name: "Wolves", LeaderAccountID: players[0].AccountID, LeaderName: "first", LeaderClass: 1, LeaderLevel: 50})
	if err != nil {
		t.Fatal(err)
	}
	if _, err = db.AddMember(ctx, store.GuildAddMember{AccountID: players[1].AccountID, GuildID: guild.ID, Name: "second", Class: 1, Level: 50, MaxMembers: 10}); err != nil {
		t.Fatal(err)
	}
	r := eventRealmWithMail(t, db)
	if err = r.installContest(d); err != nil {
		t.Fatal(err)
	}
	now := time.Date(2090, 2, 1, 12, 30, 0, 0, shanghai)
	callWorld(t, r.World(d.Map), func(w *World) error {
		c := w.contest
		// Installation may have occurred during a live Shanghai window.
		c.tick(w, now.Add(-time.Minute))
		c.tick(w, now)
		mob := c.mob
		if mob == nil || !c.inside(players[0]) {
			return fmt.Errorf("missing spawn or zone")
		}
		req := proto.TeleportReq{MapID: d.Map, BossID: "world:" + d.ID}
		row, msg := w.contestDestination(req)
		if msg != "" || row.X != d.X || row.Y != d.Y || row.Calendar.EndMS != now.Add(30*time.Minute).UnixMilli() || len(row.Calendar.Rewards) != len(d.Rewards) || row.Calendar.Rewards[0].Items[0] != r.content.Items[d.Rewards[0].Items[0]].Name {
			return fmt.Errorf("bad travel or calendar: %+v %s", row, msg)
		}
		if _, msg := w.contestDestination(proto.TeleportReq{MapID: "other", BossID: req.BossID}); msg == "" {
			return fmt.Errorf("accepted spoofed destination")
		}
		rotation := row.Calendar.Rotation
		if len(rotation) != 6 || rotation[0].StartMS != now.UnixMilli() || rotation[1].StartMS != row.NextMS || rotation[2].StartMS != now.Add(24*time.Hour).UnixMilli() || rotation[3].TplID != rotation[0].TplID || rotation[1].Loot[2].Item != "攻防种子宝石" {
			return fmt.Errorf("bad calendar: %+v", rotation)
		}
		a, b, k := players[0], players[1], players[2]
		w.killPlayer(b, a, now)
		if a.PKCount != 0 || b.ReviveAt != now.Add(5*time.Second) {
			return fmt.Errorf("zone penalty or delay")
		}
		w.revivePlayer(b)
		if b.Dead || b.HP != b.MaxHP {
			return fmt.Errorf("failed to respawn")
		}
		b.X, b.Y = d.X, d.Y
		d.PKPenalty = true
		w.killPlayer(b, a, now)
		if a.PKCount != 1 {
			return fmt.Errorf("configured PK penalty ignored")
		}
		w.revivePlayer(b)
		b.X, b.Y = d.X, d.Y
		w.applyDamage(a, mob, 0, 30000, now, false)
		a.ID += 100 // reconnect changes session entity ID only
		w.applyDamage(a, mob, 0, 15000, now, false)
		w.applyDamage(b, mob, 0, 15000, now, false)
		if mob.MaxHP != 62500 || mob.HP != 2500 {
			return fmt.Errorf("scale %d/%d", mob.HP, mob.MaxHP)
		}
		c.tick(w, now.Add(time.Second))
		snap := r.contestBoard.Load()
		if snap.personal[a.AccountID].Damage != 45000 || snap.board.Guilds[0].Damage != 60000 {
			return fmt.Errorf("bad live rows %+v", snap)
		}
		w.startReturn(mob)
		if mob.HP != 2500 {
			return fmt.Errorf("leash healed boss")
		}
		w.applyDamage(k, mob, 0, 999999, now.Add(2*time.Second), false)
		if c.mob != nil || c.pending != nil || c.champion != "Wolves" {
			return fmt.Errorf("failed to settle")
		}
		if _, msg := w.contestDestination(req); msg == "" {
			return fmt.Errorf("travel after kill")
		}
		c.tick(w, now.Add(time.Minute))
		if c.mob != nil {
			return fmt.Errorf("duplicate spawn")
		}
		return nil
	})
	opening, data, err := db.LastBossContest(d.ID)
	if err != nil || opening != now.UnixMilli() {
		t.Fatal(opening, err)
	}
	var res contestResult
	if err = json.Unmarshal(data, &res); err != nil || res.Killer != players[2].AccountID || res.Players[2].Damage != 15000 || res.Guilds[0].Damage != 60000 {
		t.Fatalf("%s %v", data, err)
	}
	if err = db.SettleBossContest(d.ID, opening, data, d.mails(res)); err != nil {
		t.Fatal(err)
	}
	callWorld(t, r.World(d.Map), func(w *World) error {
		c := w.contest
		c.tick(w, now.Add(8*time.Hour))
		if c.mob == nil {
			return fmt.Errorf("missing second opening")
		}
		id := c.mob.ID
		if c.mob.TplID != 38 || r.contestBoard.Load().board.Encounter.Name != "冰霜巨蛛" {
			return fmt.Errorf("wrong second boss: %d", c.mob.TplID)
		}
		end := now.Add(8*time.Hour + 30*time.Minute)
		w.applyDamage(players[0], c.mob, 0, 999999, end, false)
		if c.mob == nil || len(c.scores) != 0 {
			return fmt.Errorf("credited damage at withdrawal boundary")
		}
		c.tick(w, end)
		if c.mob != nil || w.entities[id] != nil || c.pending != nil || r.contestBoard.Load().board.Live || r.schedule.snapshot("").Bosses[0].NextMS != now.Add(24*time.Hour).UnixMilli() {
			return fmt.Errorf("timeout did not retire boss or update countdown")
		}
		return nil
	})
	for i, p := range players {
		m, err := db.ListMails(ctx, p.AccountID, 10)
		if err != nil || len(m) != 1 {
			t.Fatal(i, m, err)
		}
		a := m[0].Attachments
		if a[len(a)-2].TplID != []int{203, 202, 202}[i] {
			t.Fatal("wrong contribution tier", i, a)
		}
		if a[len(a)-1].Gold != []int{50000, 30000, 40000}[i] {
			t.Fatal(i, a)
		}
	}
}
