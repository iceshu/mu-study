package game

import (
	"context"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/conf"
	"mirserver/internal/store"
)

func warConfig(t *testing.T) GuildWarConfig {
	t.Helper()
	c, err := LoadGuildWarConfig(filepath.Join(moduleRoot(t), "configs/guild_war.yaml"))
	if err != nil {
		t.Fatal(err)
	}
	return c
}
func TestGuildWarWindow(t *testing.T) {
	c := warConfig(t)
	start := time.Date(2026, 1, 1, 12, 0, 0, 0, time.UTC)
	a := guildWar{cfg: c}
	a.reset(start.Add(-time.Minute))
	if a.active(start.Add(-time.Second)) || !a.active(start) || !a.active(start.Add(29*time.Minute)) || a.active(start.Add(30*time.Minute)) {
		t.Fatal("Shanghai 20:00-20:30")
	}
	a.reset(start.Add(30 * time.Minute))
	if !a.start.Equal(start.Add(24 * time.Hour)) {
		t.Fatal(a.start)
	}
	a.cfg.Manual = true
	a.boot = start.Add(-time.Hour)
	a.reset(a.boot)
	if !a.active(a.boot) || a.active(a.boot.Add(31*time.Minute)) {
		t.Fatal("manual duration")
	}
}
func TestGuildWarCaptureAndPK(t *testing.T) {
	now := time.Now()
	a := &guildWar{cfg: warConfig(t), boot: now}
	a.cfg.Manual = true
	a.reset(now)
	w := &World{instance: true, war: a}
	p := &Entity{warGuild: 3, X: 24, Y: 40}
	q := &Entity{warGuild: 3, X: 24, Y: 40}
	if w.pvpBlock(p, q, now) == "" {
		t.Fatal("friendly fire")
	}
	q.warGuild = 4
	if w.pvpBlock(p, q, now) != "" {
		t.Fatal("war requires PK mode")
	}
	w.notePlayerKill(p, q, now)
	if a.score[3] != a.cfg.Kill || p.PKCount != 0 {
		t.Fatal("kill/PK")
	}
	a.step([]*Entity{p})
	p.Dead = true
	a.step([]*Entity{p})
	if a.flags[0].Progress != 0 {
		t.Fatal("dead still capturing")
	}
	p.Dead = false
	a.step([]*Entity{p})
	a.step([]*Entity{p, q})
	if a.flags[0].Progress != 0 || !a.flags[0].Contested {
		t.Fatal("contested")
	}
	for range a.cfg.Capture {
		a.step([]*Entity{p})
	}
	a.step(nil)
	if a.flags[0].Contested || a.flags[0].Owner != 3 || a.score[3] != a.cfg.Kill+2*a.cfg.Hold {
		t.Fatal(a.flags, a.score)
	}
	for range a.cfg.Capture {
		a.step([]*Entity{q})
	}
	if a.flags[0].Owner != 4 || a.score[4] != a.cfg.Hold {
		t.Fatal("recapture")
	}
}
func TestGuildWarPersonalCredit(t *testing.T) {
	now := time.Now()
	a := &guildWar{cfg: warConfig(t), boot: now}
	a.cfg.Manual = true
	a.reset(now)
	w := &World{war: a, content: &Content{}}
	p := &Entity{AccountID: 7, warGuild: 3}
	q := &Entity{AccountID: 9, warGuild: 4}
	w.notePlayerKill(p, q, now)
	a.publish()
	view := a.view.Load()
	w.notePlayerKill(p, q, now)
	if view.kills[7] != 1 || a.kills[7] != 2 || a.kills[9] != 0 {
		t.Fatal("personal credit must be per account and snapshot")
	}
	a.reset(now)
	if len(a.kills) != 0 {
		t.Fatal("credit carried across matches")
	}
}

func TestGuildWarCrownAndPersistence(t *testing.T) {
	ctx := context.Background()
	path := filepath.Join(t.TempDir(), "war.db")
	db, err := store.OpenSQLite(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	for _, name := range []string{"leader", "member"} {
		if _, err := db.Create(ctx, name, "test", 1); err != nil {
			t.Fatal(err)
		}
	}
	g, err := db.CreateGuild(ctx, store.GuildCreate{Name: "苍穹", LeaderName: "a", LeaderAccountID: 1})
	if err != nil {
		t.Fatal(err)
	}
	if _, err = db.AddMember(ctx, store.GuildAddMember{AccountID: 2, GuildID: g.ID, Name: "b", MaxMembers: 50}); err != nil {
		t.Fatal(err)
	}
	maps, err := LoadMaps([]conf.MapDef{{ID: "lorencia", Path: "configs/maps/lorencia.tmj"}, {ID: "loren", Path: "configs/maps/loren.tmj"}}, moduleRoot(t))
	if err != nil {
		t.Fatal(err)
	}
	c := warConfig(t)
	c.Manual = true
	c.Tax = 101
	r, err := NewRealm(RealmOptions{Maps: maps, DefaultMap: "lorencia", Guilds: db, GuildWar: c, Log: discardLog()})
	if err != nil {
		t.Fatal(err)
	}
	if r.war.world == r.World("loren") || !r.war.world.instance {
		t.Fatal("shared Loren")
	}
	callWorld(t, r.war.world, func(w *World) error {
		a := w.war
		a.score[g.ID] = 100
		a.names[g.ID] = g.Name
		a.running = true
		a.tick(w, a.end)
		return nil
	})
	lord := r.war.view.Load().Lord
	if lord.ID != g.ID || r.World("loren").displayTitle(&Entity{warGuild: g.ID}) != "罗兰城主" {
		t.Fatal(lord)
	}
	r.Stop()
	db.Close()
	db, err = store.OpenSQLite(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	if last, err := db.LastLord(); err != nil || last != lord {
		t.Fatal(last, err)
	}
	if err := db.Crown(lord, 101); err != nil {
		t.Fatal(err)
	}
	for id := int64(1); id <= 2; id++ {
		rows, err := db.ListMails(ctx, id, 10)
		if err != nil || len(rows) != 1 || len(rows[0].Attachments) != 1 || rows[0].Attachments[0].Gold != 52-int(id) {
			t.Fatal(rows, err)
		}
	}
}
