package game

import (
	"context"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/conf"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestGuildOpsWorld(t *testing.T) {
	cfg := defaultGuildConfig()
	dir := filepath.Join(moduleRoot(t), "configs")
	content, err := LoadContent(dir)
	if err != nil {
		t.Fatal(err)
	}
	maps, err := LoadMaps([]conf.MapDef{{ID: "lorencia", Path: "configs/maps/lorencia.tmj"}, {ID: "noria", Path: "configs/maps/noria.tmj"}}, moduleRoot(t))
	if err != nil {
		t.Fatal(err)
	}
	if err = cfg.LoadMap(filepath.Join(dir, "guildmap.yaml")); err != nil {
		t.Fatal(err)
	}
	path := filepath.Join(dir, "guildops.yaml")
	if cfg.LoadOps(path, content.Items, maps[:1]) == nil {
		t.Fatal("unknown map")
	}
	if err = cfg.LoadOps(path, content.Items, maps); err != nil {
		t.Fatal(err)
	}
	r, db := newGuildTestRealm(t, cfg)
	ctx := context.Background()
	a, err := db.Create(ctx, "chief", "h", 1)
	if err != nil {
		t.Fatal(err)
	}
	g, err := db.CreateGuild(ctx, store.GuildCreate{Name: "Sun", LeaderAccountID: a.ID})
	if err != nil {
		t.Fatal(err)
	}
	w := &World{realm: r, mapID: "lorencia", content: content}
	e := &Entity{Kind: "player", ID: 1, AccountID: a.ID, Gold: 100, Level: 1, Class: 1}
	e.Inv[0] = Item{TplID: 201, Count: 5}
	q := proto.GuildOp{Action: "deposit", GuildID: g.ID, Kind: "item", Tpl: 201, Count: 3, Token: bagToken(e)}
	e.Inv[0].Count = 4
	if w.guildOp(e, q).OK || e.Inv[0].Count != 4 {
		t.Fatal("stale bag")
	}
	q.Token = bagToken(e)
	q.Tpl = 202
	if w.guildOp(e, q).OK {
		t.Fatal("swapped template")
	}
	q.Tpl = 201
	if res := w.guildOp(e, q); !res.OK || e.Inv[0].Count != 1 || w.guildOp(e, q).OK {
		t.Fatal(res, e.Inv[0])
	}
	if p, err := db.LoadPlayer(ctx, a.ID); err != nil || len(p.Inventory) != 1 || p.Inventory[0].Count != 1 {
		t.Fatal(p.Inventory, err)
	}
	view, err := r.guilds.syncOf(g.ID)
	if err != nil || view.Ops.Bank.Rev != 1 || view.Ops.Zones[0].Owned {
		t.Fatal(view.Ops, err)
	}
	if res := w.guildOp(e, proto.GuildOp{GuildID: g.ID, Action: "approve", Request: view.Ops.Bank.Entries[0].ID, Rev: 1}); !res.OK {
		t.Fatal(res)
	}
	q = proto.GuildOp{GuildID: g.ID, Action: "deposit", Kind: "gold", Count: 101, Rev: 2}
	if w.guildOp(e, q).OK || e.Gold != 100 {
		t.Fatal("overdraft")
	}
	q.Count = 70
	if !w.guildOp(e, q).OK || e.Gold != 30 {
		t.Fatal("gold escrow")
	}
	if res := w.guildCapture(e, proto.GuildCapture{GuildID: g.ID, Node: 1, Attempt: 1, Day: dailyDate(time.Now())}); !res.OK {
		t.Fatal(res)
	}
	view, err = r.guilds.syncOf(g.ID)
	if err != nil || !view.Ops.Zones[0].Owned {
		t.Fatal(err, view.Ops)
	}
}

func TestGuildTerritoryBoundary(t *testing.T) {
	now := time.Now()
	cfg := defaultGuildConfig()
	cfg.Ops = &GuildOpsConfig{Zones: []proto.Territory{{Node: 1, Map: "lorencia", X: 20, Y: 20, Radius: 5, Attack: 8}}}
	b := newGuildBook(cfg, nil)
	db, err := store.OpenSQLite(context.Background(), filepath.Join(t.TempDir(), "zone.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	b.db = db
	b.bonus[1] = guildBonus{held: [5]bool{true}, until: now.Add(time.Minute)}
	b.bonus[2] = guildBonus{held: [5]bool{false, true}, until: now.Add(time.Minute)}
	e := &Entity{Kind: "player", Class: 1, AccountID: 1, X: 25, Y: 15}
	w := &World{realm: &Realm{guilds: b}, mapID: "lorencia", bySession: map[string]int64{"s": 1}, entities: map[int64]*Entity{1: e}}
	w.recompute(e, false)
	base := e.Atk
	check := func(want int) {
		t.Helper()
		w.tickTerritory(now)
		if e.Atk != base+want || w.attrSyncAt(e, now).TerritoryAttack != want {
			t.Fatal(e.Atk, base, want)
		}
	}
	check(8)
	check(8)
	e.X++
	check(0)
	e.X--
	check(8)
	w.mapID = "noria"
	check(0)
	w.mapID = "lorencia"
	e.AccountID = 2
	check(0)
	e.AccountID = 3
	check(0)
	e.AccountID = 1
	check(8)
	now = now.Add(time.Minute)
	check(0)
	now = now.Add(-time.Minute)
	check(8)
	b.unbind(1)
	check(0)
}
