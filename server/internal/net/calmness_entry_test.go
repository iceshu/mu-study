package net_test

import (
	"context"
	"encoding/json"
	"fmt"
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
	"nhooyr.io/websocket"
)

// Real config, NPC 1033 and command 1049, isolated loopback + in-memory DB.
func TestCalmnessTeleportEntry(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	cfg, err := conf.Load(filepath.Join(moduleRoot(t), "configs/server.yaml"))
	if err != nil {
		t.Fatal(err)
	}
	cfg.Listen = "127.0.0.1:0"
	maps, err := game.LoadMaps(cfg.Maps, moduleRoot(t))
	if err != nil {
		t.Fatal(err)
	}
	content, err := game.LoadContent(filepath.Join(moduleRoot(t), "configs"))
	if err != nil {
		t.Fatal(err)
	}
	mem := store.NewMemory()
	logger := slog.New(slog.NewTextHandler(io.Discard, nil))
	srv := gamenet.New(cfg, mem, logger)
	realm, err := game.NewRealm(game.RealmOptions{Maps: maps, DefaultMap: cfg.DefaultMap, Content: content, Accounts: srv.Accounts(), Players: mem, Log: logger})
	if err != nil {
		t.Fatal(err)
	}
	defer realm.Stop()
	realm.Register(srv)
	addr, err := srv.Start()
	if err != nil {
		t.Fatal(err)
	}
	defer func() {
		c, done := context.WithTimeout(context.Background(), 3*time.Second)
		defer done()
		_ = srv.Shutdown(c)
	}()
	for i, tc := range []struct {
		level, gold int
		message     string
	}{
		{149, 20000, "level too low"}, {150, 9999, "not enough gold"}, {150, 20000, ""},
	} {
		t.Run(fmt.Sprintf("level%d_gold%d", tc.level, tc.gold), func(t *testing.T) {
			conn := dial(t, ctx, addr)
			defer conn.Close(websocket.StatusNormalClosure, "bye")
			name := fmt.Sprintf("calmness_entry_%d", i)
			token := loginUser(t, ctx, conn, name)
			acc, err := mem.GetByUsername(ctx, name)
			if err != nil {
				t.Fatal(err)
			}
			if err := mem.SavePlayer(ctx, store.PlayerData{AccountID: acc.ID, Name: name, Class: 1, Level: tc.level, Gold: tc.gold, MapID: "devias", X: 37, Y: 13}); err != nil {
				t.Fatal(err)
			}
			frames := readFrames(ctx, conn)
			writeFrame(t, ctx, conn, proto.CmdC2SEnterGame, 1, proto.EnterGameReq{Token: token})
			enter := decodeEnter(t, waitPred(t, frames, 5*time.Second, "enter", func(f proto.Frame) bool { return f.Cmd == proto.CmdS2CEnterGameResult })).body
			if !enter.OK || enter.MapID != "devias" {
				t.Fatalf("enter %+v", enter)
			}
			writeFrame(t, ctx, conn, proto.CmdC2SNpcTalk, 2, proto.NpcTalkReq{NpcID: 9203})
			frame := waitPred(t, frames, 5*time.Second, "teleport NPC", func(f proto.Frame) bool { return f.Cmd == proto.CmdS2CNpcDialog && f.Seq == 2 })
			var dialog proto.NpcDialog
			if err := json.Unmarshal(frame.Payload, &dialog); err != nil {
				t.Fatal(err)
			}
			found := false
			for _, target := range dialog.Teleports {
				if target.MapID == "calmness" {
					found = target.Name == "安宁池" && target.MinLevel == 150 && target.Fee == 10000
				}
			}
			if !dialog.OK || dialog.Kind != "teleport" || !found {
				t.Fatalf("NPC dialog %+v", dialog)
			}
			writeFrame(t, ctx, conn, proto.CmdC2STeleport, 3, proto.TeleportReq{MapID: "calmness"})
			res := decodeTeleport(t, waitPred(t, frames, 5*time.Second, "teleport", func(f proto.Frame) bool { return f.Cmd == proto.CmdS2CTeleportResult && f.Seq == 3 }))
			if tc.message != "" {
				if res.OK || res.Msg != tc.message || res.Gold != tc.gold {
					t.Fatalf("refusal %+v", res)
				}
				// A subsequent request proves the session remains in its original world.
				writeFrame(t, ctx, conn, proto.CmdC2STeleport, 4, proto.TeleportReq{MapID: "devias"})
				again := decodeTeleport(t, waitPred(t, frames, 5*time.Second, "still devias", func(f proto.Frame) bool { return f.Cmd == proto.CmdS2CTeleportResult && f.Seq == 4 }))
				if again.OK || again.Gold != tc.gold || again.Msg != "already here" {
					t.Fatalf("after refusal %+v", again)
				}
				return
			}
			if !res.OK || res.Gold != tc.gold-10000 {
				t.Fatalf("success %+v", res)
			}
			frame = waitPred(t, frames, 5*time.Second, "arrival", func(f proto.Frame) bool { return f.Cmd == proto.CmdS2CMapChange })
			var mc proto.MapChange
			if err := json.Unmarshal(frame.Payload, &mc); err != nil {
				t.Fatal(err)
			}
			if mc.MapID != "calmness" || mc.X != 40 || mc.Y != 12 {
				t.Fatalf("arrival %+v", mc)
			}
			writeFrame(t, ctx, conn, proto.CmdC2STeleport, 5, proto.TeleportReq{MapID: "devias"})
			back := decodeTeleport(t, waitPred(t, frames, 5*time.Second, "return", func(f proto.Frame) bool { return f.Cmd == proto.CmdS2CTeleportResult && f.Seq == 5 }))
			if !back.OK || back.Gold != tc.gold-11000 {
				t.Fatalf("return %+v", back)
			}
		})
	}
}
