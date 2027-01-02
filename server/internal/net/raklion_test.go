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

// Exercise real command 1049 over a loopback WebSocket with an in-memory DB.
func TestRaklionTeleportRoundTrip(t *testing.T) {
	testTeleportRoundTrip(t, "raklion", 40, 12, 100, 5000)
}

func TestAtlansTeleportRoundTrip(t *testing.T) {
	testTeleportRoundTrip(t, "atlans", 32, 10, 100, 5000)
}

func TestTarkanTeleportRoundTrip(t *testing.T) {
	testTeleportRoundTrip(t, "tarkan", 12, 32, 120, 7000)
}

func TestKanturuRuinsTeleportRoundTrip(t *testing.T) {
	testTeleportRoundTrip(t, "kanturu_ruins", 32, 73, 160, 10000)
}

func TestIcarusTeleportRoundTrip(t *testing.T) {
	testTeleportRoundTrip(t, "icarus", 36, 80, 140, 9000)
}

func testTeleportRoundTrip(t *testing.T, destination string, x, y, gate, fee int) {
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
	mem := store.NewMemory()
	logger := slog.New(slog.NewTextHandler(io.Discard, nil))
	srv := gamenet.New(cfg, mem, logger)
	realm, err := game.NewRealm(game.RealmOptions{Maps: maps, DefaultMap: cfg.DefaultMap, Accounts: srv.Accounts(), Players: mem, Log: logger})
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
	for _, level := range []int{gate - 1, gate, 150} {
		t.Run(fmt.Sprintf("level_%d", level), func(t *testing.T) {
			conn := dial(t, ctx, addr)
			defer conn.Close(websocket.StatusNormalClosure, "bye")
			username := fmt.Sprintf("raklion_%d", level)
			token := loginUser(t, ctx, conn, username)
			acc, err := mem.GetByUsername(ctx, username)
			if err != nil {
				t.Fatal(err)
			}
			if err := mem.SavePlayer(ctx, store.PlayerData{AccountID: acc.ID, Name: username, Class: 1, Level: level, Gold: 10000, MapID: "devias", X: 40, Y: 16}); err != nil {
				t.Fatal(err)
			}
			frames := readFrames(ctx, conn)
			writeFrame(t, ctx, conn, proto.CmdC2SEnterGame, 1, proto.EnterGameReq{Token: token})
			enter := decodeEnter(t, waitPred(t, frames, 5*time.Second, "enter devias", func(f proto.Frame) bool { return f.Cmd == proto.CmdS2CEnterGameResult })).body
			if !enter.OK || enter.MapID != "devias" || enter.X != 40 || enter.Y != 16 {
				t.Fatalf("enter %+v", enter)
			}
			teleport := func(seq uint32, id string) proto.TeleportResult {
				writeFrame(t, ctx, conn, proto.CmdC2STeleport, seq, proto.TeleportReq{MapID: id})
				return decodeTeleport(t, waitPred(t, frames, 5*time.Second, "teleport result", func(f proto.Frame) bool { return f.Cmd == proto.CmdS2CTeleportResult && f.Seq == seq }))
			}
			res := teleport(2, destination)
			if level < gate {
				if res.OK || res.Msg != "level too low" || res.Gold != 10000 {
					t.Fatalf("low level result %+v", res)
				}
				t.Logf("Lv%d 1049 devias -> %s rejected: %s, gold unchanged %d", level, destination, res.Msg, res.Gold)
				return
			}
			if !res.OK || res.MapID != destination || res.Gold != 10000-fee {
				t.Fatalf("%s result %+v", destination, res)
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
			change(destination, x, y)
			if destination == "atlans" || destination == "tarkan" || destination == "icarus" || destination == "kanturu_ruins" {
				res = teleport(3, "lorencia")
				if !res.OK || res.MapID != "lorencia" || res.Gold != 10000-fee {
					t.Fatalf("free return %+v", res)
				}
				change("lorencia", 50, 55)
				return
			}
			// Walk four tiles to the client's return portal before sending 1049 again.
			path := []proto.Point{{X: 40, Y: 12}, {X: 41, Y: 12}, {X: 42, Y: 12}, {X: 43, Y: 12}, {X: 44, Y: 12}}
			writeFrame(t, ctx, conn, proto.CmdC2SMove, 3, proto.MoveReq{Path: path})
			move := decodeMoveResult(t, waitPred(t, frames, 5*time.Second, "return portal path", func(f proto.Frame) bool { return f.Cmd == proto.CmdS2CMoveResult && f.Seq == 3 })).body
			if !move.OK {
				t.Fatalf("return path %+v", move)
			}
			time.Sleep(700 * time.Millisecond)
			res = teleport(4, "devias")
			if !res.OK || res.MapID != "devias" || res.Gold != 4000 {
				t.Fatalf("return result %+v", res)
			}
			change("devias", 40, 10)
			t.Logf("Lv%d 1049 devias (40,16) -> raklion spawn (40,12), fee 5000; walk to return portal (44,12) -> devias spawn (40,10), fee 1000", level)
		})
	}
}
