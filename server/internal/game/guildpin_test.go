package game

import (
	"context"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestGuildPinPermissionsReceiptsExpiry(t *testing.T) {
	cfg := defaultGuildConfig()
	if err := cfg.LoadPin(filepath.Join(moduleRoot(t), "configs/guildpin.yaml")); err != nil {
		t.Fatal(err)
	}
	r, db := newGuildTestRealm(t, cfg)
	ctx := context.Background()
	g, err := db.CreateGuild(ctx, store.GuildCreate{Name: "苍穹", LeaderAccountID: 1, LeaderName: "长风"})
	if err != nil {
		t.Fatal(err)
	}
	for _, id := range []int64{2, 3} {
		if _, err := db.AddMember(ctx, store.GuildAddMember{GuildID: g.ID, AccountID: id, Name: "微澜", MaxMembers: 10}); err != nil {
			t.Fatal(err)
		}
	}
	now := time.Now()
	change := func(actor int64, action string, id int64, text string, want bool) {
		t.Helper()
		result := r.guilds.changePin(actor, proto.GuildPinReq{GuildID: g.ID, Action: action, Target: id, ID: id, Text: text}, now)
		if result.OK != want {
			t.Fatalf("%d %s: %+v", actor, action, result)
		}
	}
	view := func() *proto.GuildPin {
		t.Helper()
		s, err := r.guilds.syncOf(g.ID)
		if err != nil || s.Pin == nil {
			t.Fatalf("sync %v %+v", err, s)
		}
		return s.Pin
	}
	change(2, "publish", 0, "无权", false)
	change(1, "publish", 0, strings.Repeat("盟", cfg.Pin.Limit+1), false)
	change(1, "publish", 0, " 集合 ", true)
	p := view()
	if p.ID == 0 || p.Text != "集合" || p.Author != "长风" {
		t.Fatal(p)
	}
	change(4, "read", p.ID, "", false)
	change(2, "read", p.ID, "", true)
	change(2, "read", p.ID, "", true)
	if ids := view().Readers; len(ids) != 1 || ids[0] != 2 {
		t.Fatal(ids)
	}
	change(1, "promote", 2, "", true)
	change(2, "promote", 3, "", false)
	change(2, "publish", 0, "新公告", true)
	change(3, "read", p.ID, "", false)
	next := view()
	if next.ID == p.ID || len(next.Readers) != 0 {
		t.Fatal(next)
	}
	change(1, "demote", 2, "", true)
	change(2, "publish", 0, "撤职", false)
	now = now.Add(time.Duration(cfg.Pin.Hours) * time.Hour)
	change(3, "read", next.ID, "", false)
	if expired, err := db.ActivePin(ctx, g.ID, now.Unix()); err != nil || expired.ID != 0 {
		t.Fatalf("expired %+v %v", expired, err)
	}
}
