package game

import (
	"context"
	"fmt"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestGuildFeastJoin(t *testing.T) {
	cfg := defaultGuildConfig()
	if err := cfg.LoadFeast(filepath.Join(moduleRoot(t), "configs/guildfeast.yaml")); err != nil {
		t.Fatal(err)
	}
	r, db := newGuildTestRealm(t, cfg)
	ctx := context.Background()
	a, err := db.Create(ctx, "chief", "h", 1)
	if err != nil {
		t.Fatal(err)
	}
	m, err := db.Create(ctx, "mate", "h", 1)
	if err != nil {
		t.Fatal(err)
	}
	g, err := db.CreateGuild(ctx, store.GuildCreate{Name: "星辰", LeaderAccountID: a.ID})
	if err != nil {
		t.Fatal(err)
	}
	if _, err = db.AddMember(ctx, store.GuildAddMember{GuildID: g.ID, AccountID: m.ID, MaxMembers: 10}); err != nil {
		t.Fatal(err)
	}
	callWorld(t, r.World("lorencia"), func(w *World) error {
		chief := socialPlayer(w, "chief", a.ID, classWarrior, 100, 30, 30)
		mate := socialPlayer(w, "mate", m.ID, classMage, 100, 31, 30)
		chief.sess, mate.sess = &net.Session{}, &net.Session{}
		r.guilds.bind(chief)
		r.guilds.bind(mate)
		base := r.guilds.bonusPct(m.ID)
		now := time.Now()
		day := dailyDate(now)
		for _, tc := range []struct {
			who         *Entity
			action, day string
			ok          bool
		}{
			{mate, "join", day, false}, {mate, "open", day, false}, {chief, "open", "stale", false}, {chief, "open", day, true}, {chief, "open", day, false}, {&Entity{AccountID: m.ID + 1}, "join", day, false}, {mate, "join", day, true}, {mate, "join", day, false},
		} {
			req := proto.GuildFeastReq{GuildID: g.ID, Day: tc.day, Action: tc.action}
			if got := w.guildFeast(tc.who, req); got.OK != tc.ok {
				return fmt.Errorf("%+v: %+v", req, got)
			}
		}
		r.guilds.unbind(m.ID)
		r.guilds.bind(mate)
		w.grantExp(mate, 100)
		if mate.Exp != 100+base+cfg.Feast.Exp || r.guilds.bonusPct(a.ID) != base || r.guilds.bonus[m.ID].current(now.Add(24*time.Hour)).exp != base {
			return fmt.Errorf("personal buff or expiry: %d", mate.Exp)
		}
		mails, err := db.ListMails(ctx, m.ID, 10)
		if err != nil || len(mails) != 1 || len(mails[0].Attachments) != 1 || mails[0].Attachments[0].Gold != cfg.Feast.Gold {
			return fmt.Errorf("mail %+v: %v", mails, err)
		}
		view, err := r.guilds.syncOf(g.ID)
		if err != nil || !view.Feast.Open || view.Feast.Day != day {
			return fmt.Errorf("snapshot %+v: %v", view, err)
		}
		for _, row := range view.Members {
			if row.Feasted != (row.AccountID == m.ID) {
				return fmt.Errorf("attendance %+v", row)
			}
		}
		return nil
	})
}
