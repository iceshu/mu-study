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

// Keep fee assertions independent of when the world's reward tick runs.
func earnedLevelRewards(content *game.Content, level int) store.Achievements {
	var progress store.Achievements
	for _, a := range content.Achievements {
		if a.Metric == "level" && level >= a.Goal {
			progress.Unlocked |= 1 << (a.ID - 1)
		}
	}
	return progress
}

// Real 1049 commands, loopback only, with no persistent database.
func TestDeviasTeleportRoundTrip(t *testing.T) {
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
	if proto.CmdC2STeleport != 1049 {
		t.Fatal("teleport command changed")
	}
	for _, level := range []int{19, 20, 40} {
		t.Run(fmt.Sprintf("level_%d", level), func(t *testing.T) {
			conn := dial(t, ctx, addr)
			defer conn.Close(websocket.StatusNormalClosure, "bye")
			username := fmt.Sprintf("devias_%d", level)
			token := loginUser(t, ctx, conn, username)
			acc, err := mem.GetByUsername(ctx, username)
			if err != nil {
				t.Fatal(err)
			}
			progress := earnedLevelRewards(content, level)
			if err := mem.SavePlayer(ctx, store.PlayerData{AccountID: acc.ID, Name: username, Class: 1, Level: level, Achievements: progress, Gold: 2000, MapID: "lorencia", X: 56, Y: 55}); err != nil {
				t.Fatal(err)
			}
			frames := readFrames(ctx, conn)
			writeFrame(t, ctx, conn, proto.CmdC2SEnterGame, 1, proto.EnterGameReq{Token: token})
			enter := decodeEnter(t, waitPred(t, frames, 5*time.Second, "enter lorencia", func(f proto.Frame) bool { return f.Cmd == proto.CmdS2CEnterGameResult })).body
			if !enter.OK || enter.MapID != "lorencia" || enter.X != 56 || enter.Y != 55 {
				t.Fatalf("enter %+v", enter)
			}
			teleport := func(seq uint32, id string) proto.TeleportResult {
				writeFrame(t, ctx, conn, proto.CmdC2STeleport, seq, proto.TeleportReq{MapID: id})
				return decodeTeleport(t, waitPred(t, frames, 5*time.Second, "teleport result", func(f proto.Frame) bool { return f.Cmd == proto.CmdS2CTeleportResult && f.Seq == seq }))
			}
			res := teleport(2, "devias")
			if level < 20 {
				if res.OK || res.Msg != "level too low" || res.Gold != 2000 {
					t.Fatalf("low level %+v", res)
				}
				return
			}
			if !res.OK || res.MapID != "devias" || res.Gold != 1000 {
				t.Fatalf("devias %+v", res)
			}
			change := func(id string, x, y int) {
				f := waitPred(t, frames, 5*time.Second, "map change", func(f proto.Frame) bool { return f.Cmd == proto.CmdS2CMapChange })
				var mc proto.MapChange
				if err := json.Unmarshal(f.Payload, &mc); err != nil {
					t.Fatal(err)
				}
				if mc.MapID != id || mc.X != x || mc.Y != y {
					t.Fatalf("map change %+v", mc)
				}
			}
			change("devias", 40, 10)
			writeFrame(t, ctx, conn, proto.CmdC2SMove, 3, proto.MoveReq{Path: []proto.Point{{X: 40, Y: 10}, {X: 41, Y: 10}, {X: 42, Y: 10}, {X: 43, Y: 10}, {X: 44, Y: 10}}})
			move := decodeMoveResult(t, waitPred(t, frames, 5*time.Second, "return path", func(f proto.Frame) bool { return f.Cmd == proto.CmdS2CMoveResult && f.Seq == 3 })).body
			if !move.OK {
				t.Fatalf("return path %+v", move)
			}
			time.Sleep(700 * time.Millisecond)
			res = teleport(4, "lorencia")
			if !res.OK || res.MapID != "lorencia" || res.Gold != 1000 {
				t.Fatalf("return %+v", res)
			}
			change("lorencia", 50, 55)
		})
	}
}
