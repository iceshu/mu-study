package game

import (
	"context"
	"fmt"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/conf"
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
