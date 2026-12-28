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

// TestBloodCastleEntryAndReturn runs a short Blood Castle schedule: the
// entrance opens with the server, the player walks to the 大天使使者, enters,
// lands in the castle with live event state, the run times out, and the
// player is sent back to Lorencia.
func TestBloodCastleEntryAndReturn(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	t.Cleanup(cancel)

	cfg := conf.Config{Listen: "127.0.0.1:0", WSPath: "/ws", HeartbeatTimeoutSec: 60, DefaultMap: "lorencia",
		Maps: []conf.MapDef{
			{ID: "lorencia", Path: "configs/maps/lorencia.tmj"},
			{ID: "bloodcastle", Path: "configs/maps/bloodcastle.tmj", Instance: true},
		}}
	cfg.Normalize()
	maps, err := game.LoadMaps(cfg.Maps, moduleRoot(t))
	if err != nil {
		t.Fatal(err)
	}
	content, err := game.LoadContent(filepath.Join(moduleRoot(t), "configs"))
	if err != nil {
		t.Fatal(err)
	}
	events := []game.EventDef{{
		ID: "bloodcastle", Name: "血色城堡", Kind: "bloodcastle", Map: "bloodcastle",
		MinLevel: 1, EverySec: 120, OpenSec: 6, DurationSec: 3, LingerSec: 1,
		EntryX: 15, EntryY: 5, Kills: 5,
	}}
	logger := slog.New(slog.NewTextHandler(io.Discard, nil))
	mem := store.NewMemory()
	srv := gamenet.New(cfg, mem, logger)
	realm, err := game.NewRealm(game.RealmOptions{Maps: maps, DefaultMap: "lorencia", Accounts: srv.Accounts(),
		Players: mem, Content: content, Events: events, Log: logger})
	if err != nil {
		t.Fatal(err)
	}
	realm.Register(srv)
	t.Cleanup(realm.Stop)
	addr, err := srv.Start()
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		sctx, scancel := context.WithTimeout(context.Background(), 3*time.Second)
		defer scancel()
		_ = srv.Shutdown(sctx)
	})
	waitHealth(t, "http://"+addr+"/healthz")

	conn := dial(t, ctx, addr)
	defer conn.Close(websocket.StatusNormalClosure, "bye")
	token := loginUser(t, ctx, conn, "castle_runner")
	frames := readFrames(ctx, conn)
	writeFrame(t, ctx, conn, proto.CmdC2SEnterGame, 1, proto.EnterGameReq{Token: token})
	waitPred(t, frames, 5*time.Second, "enter", func(f proto.Frame) bool { return f.Cmd == proto.CmdS2CEnterGameResult })
	waitPred(t, frames, 5*time.Second, "schedule", func(f proto.Frame) bool { return f.Cmd == proto.CmdS2CEventSchedule })

	// 大天使使者 (npc 6) stands at (57,54); (56,55) is within talk range.
	path := []proto.Point{{X: 50, Y: 55}}
	for x := 51; x <= 56; x++ {
		path = append(path, proto.Point{X: x, Y: 55})
	}
	writeFrame(t, ctx, conn, proto.CmdC2SMove, 2, proto.MoveReq{Path: path})
	time.Sleep(time.Second)

	writeFrame(t, ctx, conn, proto.CmdC2SEventEnter, 3, proto.EventEnterReq{EventID: "bloodcastle", NpcID: 6})
	var enter proto.EventEnterResult
	if err := json.Unmarshal(waitPred(t, frames, 5*time.Second, "event enter", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CEventEnter && f.Seq == 3
	}).Payload, &enter); err != nil || !enter.OK {
		t.Fatalf("enter %+v %v", enter, err)
	}
	var into proto.MapChange
	_ = json.Unmarshal(waitPred(t, frames, 5*time.Second, "into castle", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CMapChange
	}).Payload, &into)
	if into.MapID != "bloodcastle" || into.X != 15 || into.Y != 5 {
		t.Fatalf("map change %+v", into)
	}
	var state proto.EventState
	waitPred(t, frames, 15*time.Second, "event failed", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CEventState && json.Unmarshal(f.Payload, &state) == nil && state.Result == "fail"
	})
	var home proto.MapChange
	_ = json.Unmarshal(waitPred(t, frames, 10*time.Second, "back home", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CMapChange
	}).Payload, &home)
	if home.MapID != "lorencia" || home.X != 50 || home.Y != 55 {
		t.Fatalf("home %+v", home)
	}
}
