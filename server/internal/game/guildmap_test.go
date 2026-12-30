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

func TestGuildMapCapture(t *testing.T) {
	cfg := defaultGuildConfig()
	if err := cfg.LoadMap(filepath.Join(moduleRoot(t), "configs/guildmap.yaml")); err != nil {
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
		for _, tc := range []struct {
			who           *Entity
			node, attempt int
			ok            bool
		}{
			{&Entity{AccountID: m.ID + 1}, 1, 1, false}, {chief, 0, 1, false}, {chief, 5, 1, false}, {chief, 1, 1, true}, {chief, 2, 1, false}, {mate, 1, 1, false}, {chief, 2, 2, true}, {chief, 3, 3, false}, {mate, 4, 1, false}, {mate, 3, 1, true}, {mate, 4, 2, true},
		} {
			req := proto.GuildCapture{GuildID: g.ID, Day: dailyDate(time.Now()), Node: tc.node, Attempt: tc.attempt}
			if got := w.guildCapture(tc.who, req); got.OK != tc.ok {
				return fmt.Errorf("%+v: %+v", req, got)
			}
		}
		w.grantExp(mate, 100)
		if mate.Exp != 100+base+5 || r.guilds.goldPct(a.ID) != 10 || r.guilds.goldPct(m.ID+1) != 0 {
			return fmt.Errorf("map bonuses: %d / %d", mate.Exp, r.guilds.goldPct(a.ID))
		}
		view, err := r.guilds.syncOf(g.ID)
		if err != nil {
			return err
		}
		if !view.Map.Nodes[4].Open || view.Members[0].Captures != 2 || view.Members[1].Captures != 2 {
			return fmt.Errorf("sync %+v", view)
		}
		if w.guildLeave(mate) != msgOK || r.guilds.goldPct(m.ID) != 0 {
			return fmt.Errorf("bonus after leave")
		}
		return nil
	})
}

func TestGuildMapMonday(t *testing.T) {
	now := time.Date(2026, 1, 4, 23, 59, 59, 0, shanghai)
	next := now.Add(time.Second)
	cfg := GuildMapConfig{Daily: 2, Nodes: make([]proto.GuildMapNode, 5)}
	s := store.GuildSupply{MapWeek: "2025-12-29", Captured: [5]bool{true, true, true, true, true}}
	v := guildBonus{exp: 2, gold: 3, mapExp: 10, mapGold: 15, until: hallMonday(now).AddDate(0, 0, 7)}
	if v.current(now).exp != 12 || v.current(next).exp != 2 || v.current(next).gold != 3 {
		t.Fatal("cached weekly expiry")
	}
	req := proto.GuildCapture{Day: dailyDate(now), Node: 1, Attempt: 1}
	if _, err := cfg.capture(req, next)(0, 0, false, &s, &store.GuildQuota{}); err == nil {
		t.Fatal("stale day")
	}
	view := cfg.snapshot(&s, next)
	if view.Week != "2026-01-05" || !view.Nodes[0].Open || view.Nodes[4].Taken {
		t.Fatal(view)
	}
}
