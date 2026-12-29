package game

import (
	"context"
	"fmt"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/conf"
	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func newGuildTestRealm(t *testing.T, cfg GuildConfig) (*Realm, *store.SQLiteStore) {
	t.Helper()
	db, err := store.OpenSQLite(context.Background(), filepath.Join(t.TempDir(), "g11.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	if cfg.MaxMembers <= 0 {
		cfg = defaultGuildConfig()
	}
	maps, err := LoadMaps([]conf.MapDef{
		{ID: "lorencia", Path: "configs/maps/lorencia.tmj"},
		{ID: "newbie", Path: "configs/maps/newbie.tmj"},
		{ID: "arena", Path: "configs/maps/newbie.tmj", Instance: true},
	}, moduleRoot(t))
	if err != nil {
		t.Fatal(err)
	}
	r, err := NewRealm(RealmOptions{
		Maps: maps, DefaultMap: "lorencia", Players: db, Guilds: db, GuildCfg: cfg, Log: discardLog(),
	})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(r.Stop)
	return r, db
}

func TestLoadGuildConfig(t *testing.T) {
	cfg, err := LoadGuildConfig(filepath.Join(moduleRoot(t), "configs/guilds.yaml"))
	if err != nil {
		t.Fatal(err)
	}
	if cfg.MaxMembers != 50 || cfg.CreateGold != 1_000_000 || cfg.CreateLevel != 100 {
		t.Fatalf("cfg %+v", cfg)
	}
}

func TestGuildCreateRenameFullOffline(t *testing.T) {
	cfg := GuildConfig{MaxMembers: 3, CreateGold: 1000, CreateLevel: 10}
	r, db := newGuildTestRealm(t, cfg)
	callWorld(t, r.World("lorencia"), func(w *World) error {
		now := time.Now()
		a := socialPlayer(w, "alpha", 1, classWarrior, 50, 30, 30)
		a.Gold = 5000
		b := socialPlayer(w, "beta", 2, classMage, 50, 31, 30)
		b.Gold = 5000
		c := socialPlayer(w, "gamma", 3, classTaoist, 50, 31, 31)
		c.Gold = 5000
		d := socialPlayer(w, "delta", 4, classWarrior, 50, 32, 30)
		d.Gold = 5000

		if ok, msg, _ := w.guildCreate(a, "x"); ok || msg != msgGuildNameBad {
			return fmt.Errorf("short name: ok=%v msg=%s", ok, msg)
		}
		a.Level = 5
		if ok, msg, _ := w.guildCreate(a, "烈焰"); ok || msg != msgGuildLevel {
			return fmt.Errorf("level: ok=%v msg=%s", ok, msg)
		}
		a.Level = 50
		a.Gold = 10
		if ok, msg, _ := w.guildCreate(a, "烈焰"); ok || msg != msgNotEnoughGold {
			return fmt.Errorf("gold: ok=%v msg=%s", ok, msg)
		}
		a.Gold = 5000
		ok, msg, gold := w.guildCreate(a, "烈焰")
		if !ok || msg != msgGuildCreated || gold != 4000 || a.Gold != 4000 {
			return fmt.Errorf("create: ok=%v msg=%s gold=%d/%d", ok, msg, gold, a.Gold)
		}
		if ok, msg, _ = w.guildCreate(b, "烈焰"); ok || msg != msgGuildNameTaken {
			return fmt.Errorf("dup: ok=%v msg=%s", ok, msg)
		}
		if msg := w.guildInvite(a, b.ID, now); msg != msgGuildInvited {
			return fmt.Errorf("invite b: %s", msg)
		}
		if msg := w.guildReply(b, a.ID, true, now); msg != msgOK {
			return fmt.Errorf("b join: %s", msg)
		}
		if msg := w.guildInvite(a, c.ID, now); msg != msgGuildInvited {
			return fmt.Errorf("invite c: %s", msg)
		}
		if msg := w.guildReply(c, a.ID, true, now); msg != msgOK {
			return fmt.Errorf("c join: %s", msg)
		}
		if msg := w.guildInvite(a, d.ID, now); msg != msgGuildFull {
			return fmt.Errorf("invite full: %s", msg)
		}

		// Offline member: unbind clears session but keeps the row.
		r.guilds.unbind(c.AccountID)
		m, err := db.GetMember(context.Background(), c.AccountID)
		if err != nil || m.GuildID == 0 {
			return fmt.Errorf("offline member gone: %+v err=%v", m, err)
		}
		sync, err := r.guilds.syncOf(m.GuildID)
		if err != nil {
			return err
		}
		var sawOffline bool
		for _, row := range sync.Members {
			if row.AccountID == c.AccountID {
				sawOffline = true
				if row.Online {
					return fmt.Errorf("c still online in sync")
				}
			}
		}
		if !sawOffline {
			return fmt.Errorf("offline member missing from sync %+v", sync.Members)
		}

		// Leader cannot leave while others remain.
		if msg := w.guildLeave(a); msg != msgGuildLeaderOut {
			return fmt.Errorf("leader leave: %s", msg)
		}
		// Transfer to offline member is allowed.
		if msg := w.guildTransfer(a, c.AccountID); msg != msgOK {
			return fmt.Errorf("transfer offline: %s", msg)
		}
		g, err := db.GetGuild(context.Background(), m.GuildID)
		if err != nil || g.LeaderAccountID != c.AccountID {
			return fmt.Errorf("leader after transfer %+v err=%v", g, err)
		}
		return nil
	})
}

func TestGuildLevelAndMemberCap(t *testing.T) {
	cfg := defaultGuildConfig()
	for _, tc := range []struct{ exp, level, into, next, cap int }{
		{0, 1, 0, 100, 50}, {99, 1, 99, 100, 50}, {100, 2, 0, 300, 55},
		{399, 2, 299, 300, 55}, {400, 3, 0, 600, 60}, {18199, 9, 5499, 5500, 90},
		{18200, 10, 0, 0, 95}, {99999, 10, 0, 0, 95},
	} {
		level, into, next := guildLevel(tc.exp, cfg)
		cap := memberCap(cfg, level)
		if level != tc.level || into != tc.into || next != tc.next || cap != tc.cap {
			t.Errorf("exp %d: level=%d into=%d next=%d cap=%d, want %+v", tc.exp, level, into, next, cap, tc)
		}
	}
}

func TestGuildDonateAndExpBonus(t *testing.T) {
	cfg := defaultGuildConfig()
	cfg.CreateGold, cfg.DonateDailyMax = 0, 1
	cfg.LevelExp = []int{50, 300}
	r, db := newGuildTestRealm(t, cfg)
	ctx := context.Background()
	account, err := db.Create(ctx, "donor", "h", 1)
	if err != nil {
		t.Fatal(err)
	}
	callWorld(t, r.World("lorencia"), func(w *World) error {
		a := socialPlayer(w, "donor", account.ID, classWarrior, 100, 30, 30)
		mate := socialPlayer(w, "mate", account.ID+1, classMage, 100, 31, 30)
		out := socialPlayer(w, "out", account.ID+2, classWarrior, 100, 32, 30)
		a.sess, mate.sess = &net.Session{}, &net.Session{}
		a.Gold = 60000
		if res := w.guildDonate(a, 10000); res.OK || res.Msg != msgNotInGuild || a.Gold != 60000 {
			return fmt.Errorf("no guild: %+v gold=%d", res, a.Gold)
		}
		if ok, msg, _ := w.guildCreate(a, "星辰"); !ok {
			return fmt.Errorf("create: %s", msg)
		}
		now := time.Now()
		if msg := w.guildInvite(a, mate.ID, now); msg != msgGuildInvited {
			return fmt.Errorf("invite: %s", msg)
		}
		if msg := w.guildReply(mate, a.ID, true, now); msg != msgOK {
			return fmt.Errorf("join: %s", msg)
		}
		r.guilds.bind(mate)
		for _, tc := range []struct {
			gold int
			msg  string
		}{{-1, "bad donate tier"}, {10001, "bad donate tier"}, {200000, msgNotEnoughGold}} {
			if res := w.guildDonate(a, tc.gold); res.OK || res.Msg != tc.msg || a.Gold != 60000 {
				return fmt.Errorf("tier %d: %+v gold=%d", tc.gold, res, a.Gold)
			}
		}
		if res := w.guildDonate(a, 50000); !res.OK || res.Gold != 10000 || a.Gold != 10000 {
			return fmt.Errorf("success: %+v gold=%d", res, a.Gold)
		}
		// Check the push refreshed both caches before requesting another snapshot.
		for _, e := range []*Entity{a, mate, out} {
			w.grantExp(e, 100)
		}
		if a.Exp != 102 || mate.Exp != 102 || out.Exp != 100 {
			return fmt.Errorf("exp donor=%d mate=%d outsider=%d", a.Exp, mate.Exp, out.Exp)
		}
		if res := w.guildDonate(a, 10000); res.OK || res.Msg != "donate limit" || a.Gold != 10000 {
			return fmt.Errorf("limit refund: %+v gold=%d", res, a.Gold)
		}
		saved, err := db.LoadPlayer(ctx, a.AccountID)
		if err != nil || saved.Gold != 10000 {
			return fmt.Errorf("saved refund gold=%d err=%v", saved.Gold, err)
		}
		m, err := db.GetMember(ctx, a.AccountID)
		if err != nil {
			return err
		}
		sync, err := r.guilds.syncOf(m.GuildID)
		if err != nil || sync.Level != 2 || sync.Exp != 0 || sync.ExpNext != 300 || sync.MemberCap != 55 || sync.ExpBonusPct != 2 || len(sync.Members) != 2 {
			return fmt.Errorf("sync %+v err=%v", sync, err)
		}
		for _, row := range sync.Members {
			points, left := 0, 1
			if row.AccountID == a.AccountID {
				points, left = 50, 0
			}
			if row.Contribution != points || row.DonateLeft != left {
				return fmt.Errorf("member sync %+v", row)
			}
		}
		if msg := w.guildLeave(mate); msg != msgOK || r.guilds.bonusPct(mate.AccountID) != 0 {
			return fmt.Errorf("leave bonus not cleared: %s", msg)
		}
		return nil
	})
}

func TestGuildChatOnlyMembers(t *testing.T) {
	cfg := GuildConfig{MaxMembers: 50, CreateGold: 0, CreateLevel: 1}
	r, db := newGuildTestRealm(t, cfg)
	callWorld(t, r.World("lorencia"), func(w *World) error {
		now := time.Now()
		a := socialPlayer(w, "chatA", 11, classWarrior, 20, 30, 30)
		b := socialPlayer(w, "chatB", 12, classMage, 20, 31, 30)
		out := socialPlayer(w, "out", 13, classTaoist, 20, 40, 40)
		if ok, msg, _ := w.guildCreate(a, "聊盟"); !ok {
			return fmt.Errorf("create: %s", msg)
		}
		if msg := w.guildInvite(a, b.ID, now); msg != msgGuildInvited {
			return fmt.Errorf("invite: %s", msg)
		}
		if msg := w.guildReply(b, a.ID, true, now); msg != msgOK {
			return fmt.Errorf("join: %s", msg)
		}
		m, err := db.GetMember(context.Background(), a.AccountID)
		if err != nil {
			return err
		}
		if _, err := db.GetMember(context.Background(), out.AccountID); err == nil {
			return fmt.Errorf("outsider unexpectedly in a guild")
		}
		// Non-member: handleGuildChat is a no-op (no panic / no membership).
		w.handleGuildChat(out, proto.ChatMsg{
			FromID: out.ID, FromName: out.Name, Channel: "guild", Text: "nope",
		})
		if _, err := db.GetMember(context.Background(), out.AccountID); err == nil {
			return fmt.Errorf("outsider joined via chat")
		}
		// Member path reaches broadcastChat for the guild id.
		w.handleGuildChat(a, proto.ChatMsg{
			FromID: a.ID, FromName: a.Name, Channel: "guild", Text: "盟内你好",
		})
		if m.GuildID == 0 {
			return fmt.Errorf("missing guild id")
		}
		return nil
	})
}
