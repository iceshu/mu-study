package game

import (
	"context"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/store"
)

func siegeCfg(t *testing.T) GuildWarConfig {
	t.Helper()
	c, err := LoadSiegeConfig(filepath.Join(moduleRoot(t), "configs/siege.yaml"))
	if err != nil {
		t.Fatal(err)
	}
	return c
}

func TestSiegeQualification(t *testing.T) {
	ctx := context.Background()
	path := filepath.Join(t.TempDir(), "siege.db")
	db, err := store.OpenSQLite(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	c := siegeCfg(t)
	c.Slots = 1
	a := guildWar{cfg: c, db: db}
	a.reset(time.Now().AddDate(0, 0, 1))
	start := a.start.Unix()
	for i, name := range []string{"alpha", "beta"} {
		id := int64(i + 1)
		if _, err := db.Create(ctx, name, "test", 1); err != nil {
			t.Fatal(err)
		}
		g, err := db.CreateGuild(ctx, store.GuildCreate{Name: name, LeaderName: name, LeaderAccountID: id})
		if err != nil {
			t.Fatal(err)
		}
		if _, _, _, err = db.Donate(ctx, id, g.ID, "day", 1, 2*c.Bid); err != nil {
			t.Fatal(err)
		}
		if db.RaiseSiegeBid(start, g.ID, 99, c.Bid) == nil || db.RaiseSiegeBid(1, g.ID, id, c.Bid) == nil {
			t.Fatal("unauthorized or late")
		}
		if err := db.RaiseSiegeBid(start, g.ID, id, c.Bid); err != nil {
			t.Fatal(err)
		}
	}
	if err := a.loadBids(); err != nil {
		t.Fatal(err)
	}
	a.publish()
	first := a.view.Load()
	if !first.qualified(1) || first.qualified(2) {
		t.Fatal(first.Bids)
	}
	if err := db.RaiseSiegeBid(start, 2, 2, c.Bid); err != nil {
		t.Fatal(err)
	}
	if db.RaiseSiegeBid(start, 2, 2, c.Bid) == nil {
		t.Fatal("overspend")
	}
	if err := a.loadBids(); err != nil {
		t.Fatal(err)
	}
	a.publish()
	if !first.qualified(1) || a.view.Load().qualified(1) || !a.view.Load().qualified(2) {
		t.Fatal("bid ranking/snapshot")
	}
	supply, _, err := db.GuildSupply(ctx, 2, "day")
	if err != nil || supply.Used != 2*c.Bid {
		t.Fatal(supply, err)
	}
	if bids, err := db.SiegeBids(start+604800, 1); err != nil || len(bids) != 0 {
		t.Fatal("bid leaked into next week")
	}
}

func TestSiegeObjectivesScoreAndWave(t *testing.T) {
	c := siegeCfg(t)
	a := guildWar{cfg: c}
	sunday := time.Date(2026, 1, 4, 20, 0, 0, 0, shanghai)
	a.reset(sunday.Add(-48 * time.Hour))
	if !a.start.Equal(sunday) || a.active(a.end) {
		t.Fatal(a.start)
	}
	if !a.nextWave(sunday.Add(time.Second)).Equal(a.nextWave(sunday.Add(14*time.Second))) || !a.nextWave(sunday.Add(15*time.Second)).Equal(sunday.Add(30*time.Second)) {
		t.Fatal("wave alignment")
	}
	p := &Entity{warGuild: 1, X: 40, Y: 40}
	q := &Entity{warGuild: 2, X: 24, Y: 40}
	for range c.Capture {
		a.step([]*Entity{p})
	}
	if a.flags[1].Owner != 0 || a.score[1] != 0 {
		t.Fatal("bypassed gates")
	}
	p.X = 24
	for range 10 {
		a.step([]*Entity{p})
	}
	if a.flags[0].HP != 0 || a.flags[0].Progress != 0 {
		t.Fatal("breach before capture", a.flags)
	}
	for range c.Capture {
		a.step([]*Entity{p})
	}
	p.X = 40
	for range c.Capture {
		a.step([]*Entity{p})
	}
	if a.flags[1].Owner != 1 || a.score[1] != (1+c.Capture)*c.Hold+c.Crystal {
		t.Fatal(a.flags, a.score)
	}
	for range 10 + c.Capture {
		a.step([]*Entity{p, q})
	}
	if a.flags[1].Owner != 0 || a.score[2] != c.Hold {
		t.Fatal("lost gate did not lock crystal")
	}
	a.reset(a.end)
	if !a.start.Equal(sunday.AddDate(0, 0, 7)) {
		t.Fatal(a.start)
	}
}

func TestSiegeOwnershipRestart(t *testing.T) {
	ctx := context.Background()
	path := filepath.Join(t.TempDir(), "castle.db")
	db, err := store.OpenSQLite(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	if _, err = db.Create(ctx, "owner", "test", 1); err != nil {
		t.Fatal(err)
	}
	g, err := db.CreateGuild(ctx, store.GuildCreate{Name: "owner", LeaderName: "owner", LeaderAccountID: 1})
	if err != nil {
		t.Fatal(err)
	}
	c := siegeCfg(t)
	lord := store.CastleLord{Day: "2026-01-04", ID: g.ID, Name: g.Name}
	for range 2 {
		if err := db.CrownWithMVP(lord, c.Tax, 1, 100000); err != nil {
			t.Fatal(err)
		}
	}
	mails, err := db.ListMails(ctx, 1, 10)
	if err != nil || len(mails) != 2 || mails[0].Title != "攻城 MVP" || mails[0].Attachments[0].Gold != 100000 {
		t.Fatal(mails, err)
	}
	db.Close()
	db, err = store.OpenSQLite(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	a := &guildWar{cfg: c}
	a.lord, err = db.LastLord()
	if err != nil || a.lord != lord {
		t.Fatal(a.lord, err)
	}
	a.publish()
	w := World{realm: &Realm{war: a}}
	p := &Entity{warGuild: g.ID}
	if w.displayTitle(p) != "罗兰城主" || w.castleBonus(p).Exp != c.Exp || w.castleBonus(p).Gold != c.Gold {
		t.Fatal("missing lord perks")
	}
	a.lord.ID++
	a.publish()
	if w.castleBonus(p).Exp != 0 {
		t.Fatal("stale perk")
	}
}
