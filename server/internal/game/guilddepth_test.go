package game

import (
	"context"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestGuildDepth(t *testing.T) {
	cfg := defaultGuildConfig()
	dir := filepath.Join(moduleRoot(t), "configs")
	content, err := LoadContent(dir)
	if err != nil {
		t.Fatal(err)
	}
	if err = cfg.LoadShop(filepath.Join(dir, "guildshop.yaml"), content.Items); err != nil {
		t.Fatal(err)
	}
	if err = cfg.LoadRaid(filepath.Join(dir, "guildraid.yaml"), content.Items); err != nil {
		t.Fatal(err)
	}
	r, db := newGuildTestRealm(t, cfg)
	ctx := context.Background()
	now := time.Now()
	day := dailyDate(now)
	create := func(name string) (int64, int64) {
		a, err := db.Create(ctx, name, "h", 1)
		if err != nil {
			t.Fatal(err)
		}
		g, err := db.CreateGuild(ctx, store.GuildCreate{Name: name, LeaderAccountID: a.ID})
		if err != nil {
			t.Fatal(err)
		}
		return g.ID, a.ID
	}
	x, a := create("sky")
	y, b := create("earth")
	z, c := create("sea")
	m, err := db.Create(ctx, "mate", "h", 1)
	if err != nil {
		t.Fatal(err)
	}
	if _, err = db.AddMember(ctx, store.GuildAddMember{GuildID: x, AccountID: m.ID, MaxMembers: 10}); err != nil {
		t.Fatal(err)
	}
	pact := func(g, who, target int64, action string, want bool) {
		t.Helper()
		_, err := db.ChangePact(ctx, g, who, target, "pact_"+action)
		if (err == nil) != want {
			t.Fatalf("%s: %v", action, err)
		}
	}
	pact(x, m.ID, y, "offer", false)
	pact(x, a, x, "offer", false)
	pact(x, a, y, "offer", true)
	pact(x, a, y, "accept", false)
	pact(y, b, x, "decline", true)
	pact(x, a, y, "offer", true)
	pact(x, a, y, "cancel", true)
	pact(x, a, y, "offer", true)
	pact(z, c, y, "offer", true)
	pact(y, b, x, "accept", true)
	pact(y, b, z, "accept", false)
	pact(z, c, x, "offer", false)
	for _, gid := range []int64{x, y} {
		v, err := r.guilds.syncOf(gid)
		if err != nil || len(v.Supply.Partners) != 1 || v.Supply.Partners[0].State != "allied" {
			t.Fatalf("partners %+v %v", v.Supply, err)
		}
	}
	hit := func(g, who int64, n, want int) {
		t.Helper()
		var dealt int
		_, err := db.ChangeSupply(ctx, g, who, day, cfg.Raid.strike(&Entity{AccountID: who}, proto.GuildRaidReq{Day: day, Hit: n}, now, &dealt))
		if err != nil || dealt != want {
			t.Fatalf("hit %d want %d: %v", dealt, want, err)
		}
	}
	hit(y, b, 1, 440)
	hit(x, a, 1, 440)
	donate := func(id int64, n int) {
		if _, _, _, err := db.Donate(ctx, id, x, day, 3, n); err != nil {
			t.Fatal(err)
		}
	}
	donate(a, 2000)
	donate(m.ID, 299)
	shop := func(id int64, action string, item int, want bool) {
		t.Helper()
		_, err := db.ChangeSupply(ctx, x, id, day, cfg.changeSupply(proto.GuildShopReq{Action: action, ID: item}))
		if (err == nil) != want {
			t.Fatalf("%s %d: %v", action, item, err)
		}
	}
	shop(a, "stock", 204, true)
	for _, op := range []string{"buy", "take", "stock"} {
		shop(m.ID, op, 204, false)
	}
	donate(m.ID, 1)
	shop(m.ID, "buy", 204, true)
	shop(m.ID, "take", 204, true)
	shop(m.ID, "buy", 203, true)
	shop(m.ID, "buy", 203, false)
	for _, k := range []int{1, 2, 4, 3} {
		shop(a, "learn", k, true)
	}
	shop(a, "learn", 6, false)
	shop(m.ID, "learn", 5, false)
	shop(a, "learn", 5, true)
	shop(a, "learn", 6, true)
	shop(a, "learn", 6, false)
	hit(x, a, 2, 580)
	hit(y, b, 2, 440)
	pact(x, a, y, "break", true)
	hit(x, a, 3, 540)
	pact(y, b, x, "offer", true)
	pact(x, a, y, "accept", true)
	if err = r.guilds.disband(x, a); err != nil {
		t.Fatal(err)
	}
	hit(y, b, 3, 400)
}
