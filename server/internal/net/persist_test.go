package net_test

import (
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"path/filepath"
	"testing"
	"time"

	"nhooyr.io/websocket"

	"mirserver/internal/conf"
	"mirserver/internal/game"
	gamenet "mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

// TestRestartKeepsCharacter shuts the server down the way cmd/server does
// (SIGTERM with the player still online) and boots a new process on the same
// SQLite file: the account still logs in and the character is where it stood.
func TestRestartKeepsCharacter(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	t.Cleanup(cancel)
	dbPath := filepath.Join(t.TempDir(), "data", "mir.db")

	addr, stop := bootSQLite(t, dbPath)
	conn := dial(t, ctx, addr)
	token := loginUser(t, ctx, conn, "keeper")
	frames := readFrames(ctx, conn)
	writeFrame(t, ctx, conn, proto.CmdC2SEnterGame, 3, proto.EnterGameReq{Token: token})
	enter := decodeEnter(t, waitPred(t, frames, 5*time.Second, "enter", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CEnterGameResult
	}))
	if !enter.body.OK {
		t.Fatalf("enter %+v", enter.body)
	}
	x, y := enter.body.X, enter.body.Y
	path := []proto.Point{{X: x, Y: y + 1}, {X: x, Y: y + 2}, {X: x, Y: y + 3}}
	writeFrame(t, ctx, conn, proto.CmdC2SMove, 4, proto.MoveReq{Path: path})
	if mr := decodeMoveResult(t, waitPred(t, frames, 5*time.Second, "move", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CMoveResult && f.Seq == 4
	})); !mr.body.OK {
		t.Fatalf("move %+v", mr.body)
	}
	// 3 tiles at 8 tiles/s, plus world ticks.
	time.Sleep(time.Second)
	stop()
	_ = conn.Close(websocket.StatusNormalClosure, "bye")

	addr, stop = bootSQLite(t, dbPath)
	defer stop()
	conn = dial(t, ctx, addr)
	defer conn.Close(websocket.StatusNormalClosure, "bye")
	login := roundTrip(t, ctx, conn, proto.CmdC2SLogin, 1, proto.LoginReq{Username: "keeper", Password: "secret1"})
	var lr proto.LoginResult
	if err := json.Unmarshal(login.Payload, &lr); err != nil || !lr.OK {
		t.Fatalf("login after restart: %s", login.Payload)
	}
	frames = readFrames(ctx, conn)
	writeFrame(t, ctx, conn, proto.CmdC2SEnterGame, 2, proto.EnterGameReq{Token: lr.Token})
	again := decodeEnter(t, waitPred(t, frames, 5*time.Second, "enter after restart", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CEnterGameResult
	}))
	if !again.body.OK || again.body.MapID != "lorencia" || again.body.X != x || again.body.Y != y+3 {
		t.Fatalf("after restart %+v, want lorencia (%d,%d)", again.body, x, y+3)
	}
}

// bootSQLite starts a realm on dbPath. stop mirrors cmd/server's shutdown:
// close sessions, stop the worlds (they save everyone), then close the file.
func bootSQLite(t *testing.T, dbPath string) (string, func()) {
	t.Helper()
	cfg := conf.Config{Listen: "127.0.0.1:0", WSPath: "/ws", HeartbeatTimeoutSec: 60, DefaultMap: "lorencia",
		Maps: []conf.MapDef{{ID: "lorencia", Path: "configs/maps/lorencia.tmj"}}}
	cfg.Normalize()
	maps, err := game.LoadMaps(cfg.Maps, moduleRoot(t))
	if err != nil {
		t.Fatal(err)
	}
	db, err := store.OpenSQLite(context.Background(), dbPath)
	if err != nil {
		t.Fatal(err)
	}
	logger := slog.New(slog.NewTextHandler(io.Discard, nil))
	srv := gamenet.New(cfg, db, logger)
	realm, err := game.NewRealm(game.RealmOptions{Maps: maps, DefaultMap: cfg.DefaultMap, Accounts: srv.Accounts(), Players: db, Log: logger})
	if err != nil {
		t.Fatal(err)
	}
	realm.Register(srv)
	addr, err := srv.Start()
	if err != nil {
		t.Fatal(err)
	}
	waitHealth(t, "http://"+addr+"/healthz")
	stopped := false
	return addr, func() {
		if stopped {
			return
		}
		stopped = true
		sctx, scancel := context.WithTimeout(context.Background(), 3*time.Second)
		defer scancel()
		_ = srv.Shutdown(sctx)
		realm.Stop()
		if err := db.Close(); err != nil {
			t.Error(err)
		}
	}
}
