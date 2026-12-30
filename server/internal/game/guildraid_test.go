package game

import (
	"context"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestGuildRaidPhaseScaling(t *testing.T) {
	r := RaidConfig{HP: 9000, Daily: 3, Base: 400, Cap: 1200, Scale: []int{100, 85, 70}}
	now := time.Now()
	e := &Entity{AccountID: 1, Level: 100, Atk: 2000}
	var s store.GuildSupply
	var q store.GuildQuota
	r.snapshot(&s.Raid, now)
	for i, want := range []int{1200, 1020, 840} {
		s.Raid.Damage = i * 3000
		var dealt int
		req := proto.GuildRaidReq{Day: dailyDate(now), Hit: i + 1}
		_, err := r.strike(e, req, now, &dealt)(0, 0, false, &s, &q)
		if err != nil || dealt != want {
			t.Fatalf("phase %d: dealt %d, want %d, err %v", i+1, dealt, want, err)
		}
	}
}

func TestGuildRaidWeekly(t *testing.T) {
	cfg := defaultGuildConfig()
	dir := filepath.Join(moduleRoot(t), "configs")
	content, err := LoadContent(dir)
	if err != nil {
		t.Fatal(err)
	}
	if err = cfg.LoadRaid(filepath.Join(dir, "guildraid.yaml"), content.Items); err != nil {
		t.Fatal(err)
	}
	raid := cfg.Raid
	raid.HP = 3000
	raid.Tiers[1].Damage = 1500
	raid.Tiers[2].Damage = 1800
	_, db := newGuildTestRealm(t, cfg)
	ctx := context.Background()
	a, err := db.Create(ctx, "chief", "h", 1)
	if err != nil {
		t.Fatal(err)
	}
	b, err := db.Create(ctx, "mate", "h", 1)
	if err != nil {
		t.Fatal(err)
	}
	g, err := db.CreateGuild(ctx, store.GuildCreate{Name: "星辰", LeaderAccountID: a.ID})
	if err != nil {
		t.Fatal(err)
	}
	if _, err = db.AddMember(ctx, store.GuildAddMember{GuildID: g.ID, AccountID: b.ID, MaxMembers: 10}); err != nil {
		t.Fatal(err)
	}
	now := time.Date(2026, 1, 4, 23, 59, 0, 0, shanghai)
	day := dailyDate(now)
	hit := func(id int64, n, want int) {
		t.Helper()
		e := &Entity{AccountID: id, Level: 100, Matk: 500}
		req := proto.GuildRaidReq{GuildID: g.ID, Day: day, Hit: n}
		var dealt int
		_, err := db.ChangeSupply(ctx, g.ID, id, dailyDate(now), raid.strike(e, req, now, &dealt))
		if (err != nil) != (want == 0) || dealt != want {
			t.Fatalf("member %d hit %d: dealt %d want %d err %v", id, n, dealt, want, err)
		}
	}
	hit(b.ID+1, 1, 0)
	hit(a.ID, 1, 1000)
	hit(a.ID, 1, 0)
	hit(a.ID, 2, 850)
	hit(a.ID, 3, 850)
	hit(a.ID, 4, 0)
	hit(b.ID, 1, 300)
	hit(b.ID, 2, 0)
	raid.HP = 3600
	hit(b.ID, 2, 0) // raising HP after payout must not reopen the boss
	raid.HP = 3000
	check := func(total, chief, mate, mails int) {
		t.Helper()
		s, _, err := db.GuildSupply(ctx, g.ID, dailyDate(now))
		if err != nil {
			t.Fatal(err)
		}
		view := raid.snapshot(&s.Raid, now)
		if view.Damage != total || s.Raid.Members[a.ID] != chief || s.Raid.Members[b.ID] != mate || s.RaidFunds != raid.Funds {
			t.Fatalf("pool/fund %+v", s)
		}
		got, err := db.ListMails(ctx, a.ID, 10)
		if err != nil || len(got) != mails {
			t.Fatalf("mails %+v %v", got, err)
		}
		if mails == 2 && len(got[0].Attachments)+len(got[1].Attachments) != 3 {
			t.Fatalf("tier deliveries %+v", got)
		}
	}
	check(3000, 2700, 300, 2)
	now = now.Add(time.Minute)
	check(0, 0, 0, 2)
	hit(a.ID, 1, 0) // stale Sunday request
	day = dailyDate(now)
	hit(a.ID, 1, 1000)
	check(1000, 1000, 0, 3)
}
