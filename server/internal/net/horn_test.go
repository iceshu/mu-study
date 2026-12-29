package net_test

import (
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"mirserver/internal/conf"
	"mirserver/internal/game"
	gamenet "mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestHornAndGMRealmBroadcast(t *testing.T) {
	ctx, cancel := context.WithTimeout(t.Context(), 15*time.Second)
	defer cancel()
	cfg := conf.Config{Listen: "127.0.0.1:0", WSPath: "/ws", DefaultMap: "lorencia", Maps: []conf.MapDef{{ID: "lorencia", Path: "configs/maps/lorencia.tmj"}, {ID: "newbie", Path: "configs/maps/newbie.tmj"}}}
	cfg.Normalize()
	maps, err := game.LoadMaps(cfg.Maps, moduleRoot(t))
	if err != nil {
		t.Fatal(err)
	}
	content, err := game.LoadContent(filepath.Join(moduleRoot(t), "configs"))
	if err != nil {
		t.Fatal(err)
	}
	logger := slog.New(slog.NewTextHandler(io.Discard, nil))
	mem := store.NewMemory()
	srv := gamenet.New(cfg, mem, logger)
	r, err := game.NewRealm(game.RealmOptions{Maps: maps, DefaultMap: cfg.DefaultMap, Accounts: srv.Accounts(), Players: mem, Content: content, Log: logger, Announcements: game.AnnounceConfig{MaxRunes: 60, CooldownSec: 60}})
	if err != nil {
		t.Fatal(err)
	}
	defer r.Stop()
	r.Register(srv)
	addr, err := srv.Start()
	if err != nil {
		t.Fatal(err)
	}
	defer srv.Shutdown(ctx)
	a, b := dial(t, ctx, addr), dial(t, ctx, addr)
	defer a.CloseNow()
	defer b.CloseNow()
	ta, tb := loginUser(t, ctx, a, "horn_a"), loginUser(t, ctx, b, "horn_b")
	id, _, _ := srv.Accounts().LookupToken(ta)
	if err := mem.SavePlayer(ctx, store.PlayerData{AccountID: id, Name: "horn_a", Level: 1, Class: 1, MapID: "newbie", X: 32, Y: 32, Inventory: []store.InvSlot{{TplID: 206, Count: 2}}}); err != nil {
		t.Fatal(err)
	}
	af, bf := readFrames(ctx, a), readFrames(ctx, b)
	wait := func(ch <-chan proto.Frame, cmd uint16) proto.Frame {
		return waitPred(t, ch, 3*time.Second, "broadcast", func(f proto.Frame) bool { return f.Cmd == cmd })
	}
	writeFrame(t, ctx, a, proto.CmdC2SEnterGame, 1, proto.EnterGameReq{Token: ta})
	writeFrame(t, ctx, b, proto.CmdC2SEnterGame, 1, proto.EnterGameReq{Token: tb})
	if decodeEnter(t, wait(af, proto.CmdS2CEnterGameResult)).body.MapID != "newbie" || decodeEnter(t, wait(bf, proto.CmdS2CEnterGameResult)).body.MapID != "lorencia" {
		t.Fatal("cross-map enter")
	}
	writeFrame(t, ctx, a, proto.CmdC2SChat, 2, proto.ChatReq{Channel: "horn", Text: "集合"})
	for _, ch := range []<-chan proto.Frame{af, bf} {
		var msg proto.ChatMsg
		f := wait(ch, proto.CmdS2CChat)
		if json.Unmarshal(f.Payload, &msg) != nil || !msg.Horn || msg.Channel != "world" || msg.Text != "集合" {
			t.Fatal(string(f.Payload))
		}
	}
	admin := r.AdminHandler("test-only", "")
	for _, tc := range []struct {
		token, text string
		want        int
	}{{"bad", "维护", 401}, {"test-only", " ", 400}, {"test-only", "维护", 204}} {
		req := httptest.NewRequest("POST", "/admin/api/announce", strings.NewReader(`{"text":"`+tc.text+`"}`))
		req.Header.Set("Authorization", "Bearer "+tc.token)
		out := httptest.NewRecorder()
		admin.ServeHTTP(out, req)
		if out.Code != tc.want {
			t.Fatal(out.Code)
		}
	}
	for _, ch := range []<-chan proto.Frame{af, bf} {
		waitPred(t, ch, 3*time.Second, "GM", func(f proto.Frame) bool {
			var n proto.SysNotice
			return f.Cmd == proto.CmdS2CSysNotice && json.Unmarshal(f.Payload, &n) == nil && n.Kind == "gm" && n.Text == "维护"
		})
	}
}
