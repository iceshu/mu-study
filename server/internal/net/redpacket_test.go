package net_test

import (
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/conf"
	"mirserver/internal/game"
	gamenet "mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestWorldPacket(t *testing.T) {
	ctx, cancel := context.WithTimeout(t.Context(), 15*time.Second)
	defer cancel()
	cfg := conf.Config{Listen: "127.0.0.1:0", WSPath: "/ws", DefaultMap: "lorencia", Maps: []conf.MapDef{{ID: "lorencia", Path: "configs/maps/lorencia.tmj"}}}
	cfg.Normalize()
	maps, err := game.LoadMaps(cfg.Maps, moduleRoot(t))
	if err != nil {
		t.Fatal(err)
	}
	root := filepath.Join(moduleRoot(t), "configs")
	content, err := game.LoadContent(root)
	if err != nil {
		t.Fatal(err)
	}
	rules, err := game.LoadPacketRules(filepath.Join(root, "redpacket.yaml"))
	if err != nil {
		t.Fatal(err)
	}
	db, err := store.OpenSQLite(ctx, filepath.Join(t.TempDir(), "world.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	logger := slog.New(slog.NewTextHandler(io.Discard, nil))
	srv := gamenet.New(cfg, db, logger)
	r, err := game.NewRealm(game.RealmOptions{Maps: maps, DefaultMap: cfg.DefaultMap, Accounts: srv.Accounts(), Players: db, Mails: db, Guilds: db, Content: content, Log: logger, Packets: rules})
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
	ta, tb := loginUser(t, ctx, a, "gift_a"), loginUser(t, ctx, b, "gift_b")
	for token, name := range map[string]string{ta: "gift_a", tb: "gift_b"} {
		id, _, _ := srv.Accounts().LookupToken(token)
		if err = db.SavePlayer(ctx, store.PlayerData{AccountID: id, Name: name, Level: rules.MinLevel, Class: 1, MapID: "lorencia", Gold: 500}); err != nil {
			t.Fatal(err)
		}
	}
	af, bf := readFrames(ctx, a), readFrames(ctx, b)
	wait := func(ch <-chan proto.Frame, cmd uint16) proto.Frame {
		return waitPred(t, ch, 4*time.Second, "packet", func(f proto.Frame) bool { return f.Cmd == cmd })
	}
	writeFrame(t, ctx, a, proto.CmdC2SEnterGame, 1, proto.EnterGameReq{Token: ta})
	writeFrame(t, ctx, b, proto.CmdC2SEnterGame, 1, proto.EnterGameReq{Token: tb})
	wait(af, proto.CmdS2CEnterGameResult)
	wait(bf, proto.CmdS2CEnterGameResult)
	writeFrame(t, ctx, a, 1161, 2, map[string]any{"action": "send", "channel": "world", "total": 300, "count": 1})
	var msg proto.ChatMsg
	f := wait(af, 1162)
	t.Log(string(f.Payload))
	f = wait(bf, 1014)
	if json.Unmarshal(f.Payload, &msg) != nil || msg.PacketID < 1 || msg.Channel != "world" {
		t.Fatal(string(f.Payload))
	}
	writeFrame(t, ctx, b, 1161, 3, map[string]any{"action": "claim", "id": msg.PacketID})
	var out struct{ Packet store.Packet }
	f = wait(bf, 1162)
	if json.Unmarshal(f.Payload, &out) != nil || out.Packet.King != 1 || out.Packet.Claims[0].Gold != 300 || !out.Packet.Claims[0].Mine {
		t.Fatal(string(f.Payload))
	}
	writeFrame(t, ctx, a, 1161, 4, map[string]any{"action": "season", "total": 999999})
	f = wait(af, 1162)
	var board struct {
		Season struct {
			Me struct{ Rank, Count int }
		}
	}
	if json.Unmarshal(f.Payload, &board) != nil || board.Season.Me.Rank != 1 || board.Season.Me.Count != 300 {
		t.Fatal(string(f.Payload))
	}
}
