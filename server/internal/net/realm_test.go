package net_test

import (
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"testing"
	"time"

	"nhooyr.io/websocket"

	"mirserver/internal/conf"
	"mirserver/internal/game"
	gamenet "mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

// TestRealmTeleport covers teleport refusals, a successful map change (new
// entity id, old map despawns the player, moves are judged on the new
// terrain), world chat across maps, and logging back in on the saved map.
func TestRealmTeleport(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	t.Cleanup(cancel)

	cfg := conf.Config{Listen: "127.0.0.1:0", WSPath: "/ws", HeartbeatTimeoutSec: 60, DefaultMap: "lorencia",
		Maps: []conf.MapDef{
			{ID: "lorencia", Path: "configs/maps/lorencia.tmj"},
			{ID: "newbie", Path: "configs/maps/newbie.tmj", Name: "新手村"},
			{ID: "highland", Path: "configs/maps/newbie.tmj", MinLevel: 5},
			{ID: "pricey", Path: "configs/maps/newbie.tmj", Fee: 100},
			{ID: "arena", Path: "configs/maps/newbie.tmj", Instance: true},
		}}
	cfg.Normalize()
	maps, err := game.LoadMaps(cfg.Maps, moduleRoot(t))
	if err != nil {
		t.Fatal(err)
	}
	logger := slog.New(slog.NewTextHandler(io.Discard, nil))
	mem := store.NewMemory()
	srv := gamenet.New(cfg, mem, logger)
	realm, err := game.NewRealm(game.RealmOptions{Maps: maps, DefaultMap: cfg.DefaultMap, Accounts: srv.Accounts(), Players: mem, Log: logger})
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

	aConn := dial(t, ctx, addr)
	tokenA := loginUser(t, ctx, aConn, "walker_a")
	bConn := dial(t, ctx, addr)
	defer bConn.Close(websocket.StatusNormalClosure, "bye")
	tokenB := loginUser(t, ctx, bConn, "walker_b")
	aFrames := readFrames(ctx, aConn)
	bFrames := readFrames(ctx, bConn)

	writeFrame(t, ctx, bConn, proto.CmdC2SEnterGame, 1, proto.EnterGameReq{Token: tokenB})
	waitPred(t, bFrames, 5*time.Second, "B enter", func(f proto.Frame) bool { return f.Cmd == proto.CmdS2CEnterGameResult })
	writeFrame(t, ctx, aConn, proto.CmdC2SEnterGame, 1, proto.EnterGameReq{Token: tokenA})
	aEnter := decodeEnter(t, waitPred(t, aFrames, 5*time.Second, "A enter", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CEnterGameResult
	}))
	if !aEnter.body.OK || aEnter.body.MapID != "lorencia" {
		t.Fatalf("A enter %+v", aEnter.body)
	}
	oldID := aEnter.body.EntityID
	waitSpawn(t, bFrames, oldID, 5*time.Second)

	refusals := map[string]string{
		"highland": "level too low",
		"pricey":   "not enough gold",
		"nowhere":  "unknown map",
		"arena":    "unknown map",
		"lorencia": "already here",
	}
	seq := uint32(10)
	for mapID, want := range refusals {
		seq++
		writeFrame(t, ctx, aConn, proto.CmdC2STeleport, seq, proto.TeleportReq{MapID: mapID})
		res := decodeTeleport(t, waitPred(t, aFrames, 5*time.Second, "refusal "+mapID, func(f proto.Frame) bool {
			return f.Cmd == proto.CmdS2CTeleportResult && f.Seq == seq
		}))
		if res.OK || res.Msg != want {
			t.Fatalf("teleport %s = %+v, want %q", mapID, res, want)
		}
	}

	writeFrame(t, ctx, aConn, proto.CmdC2STeleport, 50, proto.TeleportReq{MapID: "newbie"})
	res := decodeTeleport(t, waitPred(t, aFrames, 5*time.Second, "teleport ok", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CTeleportResult && f.Seq == 50
	}))
	if !res.OK || res.MapID != "newbie" {
		t.Fatalf("teleport %+v", res)
	}
	var change proto.MapChange
	mc := waitPred(t, aFrames, 5*time.Second, "map change", func(f proto.Frame) bool { return f.Cmd == proto.CmdS2CMapChange })
	if err := json.Unmarshal(mc.Payload, &change); err != nil {
		t.Fatal(err)
	}
	if change.MapID != "newbie" || change.X != 32 || change.Y != 32 || change.EntityID == oldID || change.EntityID < 10000 {
		t.Fatalf("map change %+v (old id %d)", change, oldID)
	}
	waitPred(t, aFrames, 5*time.Second, "inventory after arrival", func(f proto.Frame) bool { return f.Cmd == proto.CmdS2CInventorySync })
	waitPred(t, bFrames, 5*time.Second, "B sees A leave", func(f proto.Frame) bool {
		var gone proto.AOIDespawn
		if f.Cmd != proto.CmdS2CAOIDespawn || json.Unmarshal(f.Payload, &gone) != nil {
			return false
		}
		for _, id := range gone.IDs {
			if id == oldID {
				return true
			}
		}
		return false
	})

	// (33,32) is open on the newbie map; on Lorencia the player would be at (50,55).
	writeFrame(t, ctx, aConn, proto.CmdC2SMove, 60, proto.MoveReq{Path: []proto.Point{{X: 32, Y: 32}, {X: 33, Y: 32}}})
	mv := decodeMoveResult(t, waitPred(t, aFrames, 5*time.Second, "move on newbie", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CMoveResult && f.Seq == 60
	}))
	if !mv.body.OK {
		t.Fatalf("move after teleport: %+v", mv.body)
	}

	writeFrame(t, ctx, aConn, proto.CmdC2SChat, 70, proto.ChatReq{Channel: "world", Text: "跨图喊话"})
	waitPred(t, bFrames, 5*time.Second, "chat across maps", func(f proto.Frame) bool {
		var msg proto.ChatMsg
		return f.Cmd == proto.CmdS2CChat && json.Unmarshal(f.Payload, &msg) == nil && msg.Text == "跨图喊话" && msg.FromID == change.EntityID
	})

	// Let the one step land (125ms) before the leave save.
	time.Sleep(300 * time.Millisecond)
	aConn.Close(websocket.StatusNormalClosure, "bye")
	// The leave save is queued on the newbie world; retry until it lands.
	deadline := time.Now().Add(3 * time.Second)
	var again proto.EnterGameResult
	for {
		conn := dial(t, ctx, addr)
		login := roundTrip(t, ctx, conn, proto.CmdC2SLogin, 2, proto.LoginReq{Username: "walker_a", Password: "secret1"})
		var lr proto.LoginResult
		if err := json.Unmarshal(login.Payload, &lr); err != nil || !lr.OK {
			t.Fatalf("relogin %s", login.Payload)
		}
		f := roundTrip(t, ctx, conn, proto.CmdC2SEnterGame, 3, proto.EnterGameReq{Token: lr.Token})
		again = decodeEnter(t, f).body
		conn.Close(websocket.StatusNormalClosure, "bye")
		if again.MapID == "newbie" || time.Now().After(deadline) {
			break
		}
		time.Sleep(100 * time.Millisecond)
	}
	if !again.OK || again.MapID != "newbie" || again.X != 33 || again.Y != 32 {
		t.Fatalf("relogin enter %+v", again)
	}
}

func decodeTeleport(t *testing.T, f proto.Frame) proto.TeleportResult {
	t.Helper()
	var body proto.TeleportResult
	if err := json.Unmarshal(f.Payload, &body); err != nil {
		t.Fatal(err)
	}
	return body
}
