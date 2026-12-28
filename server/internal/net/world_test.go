package net_test

import (
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"nhooyr.io/websocket"

	"mirserver/internal/conf"
	"mirserver/internal/game"
	gamenet "mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

// TestWorldAOIMoveChat covers enter snapshots, a legal move broadcast, a
// wall-crossing move that must not broadcast, world-chat rate limiting, and
// despawn on disconnect. The illegal move is sent first, while the entity is
// still on its spawn tile, so the rejection is the wall and not the 100ms gate.
func TestWorldAOIMoveChat(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	t.Cleanup(cancel)

	cfg := conf.Config{Listen: "127.0.0.1:0", WSPath: "/ws", HeartbeatTimeoutSec: 60}
	cfg.Normalize()
	maps, err := game.LoadMaps(cfg.Maps, moduleRoot(t))
	if err != nil {
		t.Fatal(err)
	}
	logger := slog.New(slog.NewTextHandler(io.Discard, nil))
	srv := gamenet.New(cfg, store.NewMemory(), logger)
	realm, err := game.NewRealm(game.RealmOptions{Maps: maps, DefaultMap: cfg.DefaultMap, Accounts: srv.Accounts(), Log: logger})
	if err != nil {
		t.Fatal(err)
	}
	realm.Register(srv)
	// Stop the realm after the listener, so disconnects are still applied.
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
	tokenA := loginUser(t, ctx, aConn, "hero_a")
	bConn := dial(t, ctx, addr)
	tokenB := loginUser(t, ctx, bConn, "hero_b")
	aFrames := readFrames(ctx, aConn)
	bFrames := readFrames(ctx, bConn)

	writeFrame(t, ctx, aConn, proto.CmdC2SEnterGame, 10, proto.EnterGameReq{Token: tokenA})
	aEnter := decodeEnter(t, waitPred(t, aFrames, 5*time.Second, "A enter", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CEnterGameResult
	}))
	if aEnter.frame.Seq != 10 || !aEnter.body.OK || aEnter.body.Msg != "ok" || aEnter.body.Name != "hero_a" {
		t.Fatalf("A enter %+v seq=%d", aEnter.body, aEnter.frame.Seq)
	}
	if aEnter.body.EntityID < 10000 || aEnter.body.X != 32 || aEnter.body.Y != 32 || aEnter.body.MapID != "newbie" {
		t.Fatalf("A spawn %+v", aEnter.body)
	}
	if strings.Contains(string(aEnter.frame.Payload), "secret1") {
		t.Fatal("password leaked in enter result")
	}

	writeFrame(t, ctx, bConn, proto.CmdC2SEnterGame, 20, proto.EnterGameReq{Token: tokenB})
	bEnter := decodeEnter(t, waitPred(t, bFrames, 5*time.Second, "B enter", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CEnterGameResult
	}))
	if bEnter.frame.Seq != 20 || !bEnter.body.OK || bEnter.body.Name != "hero_b" || bEnter.body.EntityID < 10000 {
		t.Fatalf("B enter %+v seq=%d", bEnter.body, bEnter.frame.Seq)
	}
	if bEnter.body.EntityID == aEnter.body.EntityID {
		t.Fatal("entity ids collided")
	}
	bView := waitSpawn(t, bFrames, aEnter.body.EntityID, 3*time.Second)
	if !spawnHas(bView, aEnter.body.EntityID, "hero_a") {
		t.Fatalf("B snapshot = %+v", bView.Entities)
	}
	aView := waitSpawn(t, aFrames, bEnter.body.EntityID, 3*time.Second)
	if !spawnHas(aView, bEnter.body.EntityID, "hero_b") {
		t.Fatalf("A snapshot of B = %+v", aView.Entities)
	}

	ax, ay := aEnter.body.X, aEnter.body.Y
	wall := make([]proto.Point, 0, ax-28+1)
	for x := ax; x >= 28; x-- {
		wall = append(wall, proto.Point{X: x, Y: ay})
	}
	writeFrame(t, ctx, aConn, proto.CmdC2SMove, 11, proto.MoveReq{Path: wall})
	rejected := decodeMoveResult(t, waitPred(t, aFrames, 3*time.Second, "illegal move", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CMoveResult
	}))
	if rejected.frame.Seq != 11 || rejected.body.OK || rejected.body.Msg != "invalid path" {
		t.Fatalf("illegal move %+v seq=%d", rejected.body, rejected.frame.Seq)
	}
	assertNoCmd(t, bFrames, proto.CmdS2CEntityMove, 200*time.Millisecond)

	time.Sleep(150 * time.Millisecond)
	legal := []proto.Point{{X: ax, Y: ay}, {X: ax + 1, Y: ay}, {X: ax + 2, Y: ay}, {X: ax + 3, Y: ay}}
	writeFrame(t, ctx, aConn, proto.CmdC2SMove, 12, proto.MoveReq{Path: legal})
	accepted := decodeMoveResult(t, waitPred(t, aFrames, 3*time.Second, "legal move", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CMoveResult
	}))
	if accepted.frame.Seq != 12 || !accepted.body.OK || accepted.body.Msg != "ok" {
		t.Fatalf("legal move %+v seq=%d", accepted.body, accepted.frame.Seq)
	}
	moved := waitPred(t, bFrames, 3*time.Second, "move broadcast", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CEntityMove
	})
	if moved.Seq != 0 {
		t.Fatalf("push seq = %d", moved.Seq)
	}
	var em proto.EntityMove
	if err := json.Unmarshal(moved.Payload, &em); err != nil {
		t.Fatal(err)
	}
	if em.EntityID != aEnter.body.EntityID || em.Speed != 8 || len(em.Path) != len(legal) {
		t.Fatalf("broadcast %+v", em)
	}
	for i := range legal {
		if em.Path[i] != legal[i] {
			t.Fatalf("path[%d] = %+v want %+v", i, em.Path[i], legal[i])
		}
	}

	texts := []string{"hello-world", "spam-2", "spam-3"}
	for i, text := range texts {
		writeFrame(t, ctx, aConn, proto.CmdC2SChat, uint32(30+i), proto.ChatReq{Channel: "world", Text: text})
	}
	chatFrame := waitPred(t, bFrames, 3*time.Second, "chat", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CChat
	})
	if chatFrame.Seq != 0 {
		t.Fatalf("chat seq = %d", chatFrame.Seq)
	}
	var chat proto.ChatMsg
	if err := json.Unmarshal(chatFrame.Payload, &chat); err != nil {
		t.Fatal(err)
	}
	if chat.FromID != aEnter.body.EntityID || chat.FromName != "hero_a" || chat.Channel != "world" || chat.Text != "hello-world" {
		t.Fatalf("chat %+v", chat)
	}
	assertNoCmd(t, bFrames, proto.CmdS2CChat, 250*time.Millisecond)

	_ = aConn.CloseNow()
	despawn := waitPred(t, bFrames, 3*time.Second, "despawn", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CAOIDespawn
	})
	if despawn.Seq != 0 {
		t.Fatalf("despawn seq = %d", despawn.Seq)
	}
	var gone proto.AOIDespawn
	if err := json.Unmarshal(despawn.Payload, &gone); err != nil {
		t.Fatal(err)
	}
	seen := false
	for _, id := range gone.IDs {
		if id == aEnter.body.EntityID {
			seen = true
		}
	}
	if !seen {
		t.Fatalf("despawn ids = %v, want %d", gone.IDs, aEnter.body.EntityID)
	}
}

func loginUser(t *testing.T, ctx context.Context, conn *websocket.Conn, username string) string {
	t.Helper()
	reg := roundTrip(t, ctx, conn, proto.CmdC2SRegister, 1, proto.RegisterReq{Username: username, Password: "secret1"})
	var rr proto.RegisterResult
	if err := json.Unmarshal(reg.Payload, &rr); err != nil || !rr.OK {
		t.Fatalf("register %s: %s", username, reg.Payload)
	}
	login := roundTrip(t, ctx, conn, proto.CmdC2SLogin, 2, proto.LoginReq{Username: username, Password: "secret1"})
	var lr proto.LoginResult
	if err := json.Unmarshal(login.Payload, &lr); err != nil || !lr.OK || len(lr.Token) != 64 {
		t.Fatalf("login %s: %s", username, login.Payload)
	}
	if strings.Contains(lr.Token, "secret1") || strings.Contains(string(login.Payload), "secret1") {
		t.Fatal("password leaked in login result")
	}
	return lr.Token
}

func writeFrame(t *testing.T, ctx context.Context, conn *websocket.Conn, cmd uint16, seq uint32, payload any) {
	t.Helper()
	body, err := json.Marshal(payload)
	if err != nil {
		t.Fatal(err)
	}
	frame, err := proto.Encode(cmd, seq, body)
	if err != nil {
		t.Fatal(err)
	}
	wctx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	if err := conn.Write(wctx, websocket.MessageBinary, frame); err != nil {
		t.Fatal(err)
	}
}

func readFrames(ctx context.Context, conn *websocket.Conn) <-chan proto.Frame {
	ch := make(chan proto.Frame, 64)
	go func() {
		defer close(ch)
		for {
			typ, data, err := conn.Read(ctx)
			if err != nil {
				return
			}
			if typ != websocket.MessageBinary {
				continue
			}
			f, err := proto.Decode(data)
			if err != nil {
				return
			}
			select {
			case ch <- f:
			case <-ctx.Done():
				return
			}
		}
	}()
	return ch
}

func waitPred(t *testing.T, ch <-chan proto.Frame, timeout time.Duration, label string, pred func(proto.Frame) bool) proto.Frame {
	t.Helper()
	timer := time.NewTimer(timeout)
	defer timer.Stop()
	for {
		select {
		case f, ok := <-ch:
			if !ok {
				t.Fatalf("connection closed while waiting for %s", label)
			}
			if pred(f) {
				return f
			}
		case <-timer.C:
			t.Fatalf("timed out waiting for %s", label)
		}
	}
}

func assertNoCmd(t *testing.T, ch <-chan proto.Frame, cmd uint16, wait time.Duration) {
	t.Helper()
	timer := time.NewTimer(wait)
	defer timer.Stop()
	for {
		select {
		case f, ok := <-ch:
			if !ok {
				t.Fatal("connection closed")
			}
			if f.Cmd == cmd {
				t.Fatalf("unexpected cmd %d payload %s", f.Cmd, f.Payload)
			}
		case <-timer.C:
			return
		}
	}
}

type enterMsg struct {
	frame proto.Frame
	body  proto.EnterGameResult
}

func decodeEnter(t *testing.T, f proto.Frame) enterMsg {
	t.Helper()
	var body proto.EnterGameResult
	if err := json.Unmarshal(f.Payload, &body); err != nil {
		t.Fatal(err)
	}
	return enterMsg{frame: f, body: body}
}

type moveResultMsg struct {
	frame proto.Frame
	body  proto.MoveResult
}

func decodeMoveResult(t *testing.T, f proto.Frame) moveResultMsg {
	t.Helper()
	var body proto.MoveResult
	if err := json.Unmarshal(f.Payload, &body); err != nil {
		t.Fatal(err)
	}
	return moveResultMsg{frame: f, body: body}
}

func waitSpawn(t *testing.T, ch <-chan proto.Frame, id int64, timeout time.Duration) proto.AOISpawn {
	t.Helper()
	var got proto.AOISpawn
	waitPred(t, ch, timeout, "aoi spawn", func(f proto.Frame) bool {
		if f.Cmd != proto.CmdS2CAOIspawn || f.Seq != 0 {
			return false
		}
		var sp proto.AOISpawn
		if err := json.Unmarshal(f.Payload, &sp); err != nil {
			t.Fatalf("spawn json: %v", err)
		}
		if !spawnHas(sp, id, "") {
			return false
		}
		got = sp
		return true
	})
	return got
}

func dial(t *testing.T, ctx context.Context, addr string) *websocket.Conn {
	t.Helper()
	conn, _, err := websocket.Dial(ctx, "ws://"+addr+"/ws", nil)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = conn.CloseNow() })
	return conn
}

func moduleRoot(t *testing.T) string {
	t.Helper()
	dir, err := os.Getwd()
	if err != nil {
		t.Fatal(err)
	}
	for {
		if _, err := os.Stat(filepath.Join(dir, "go.mod")); err == nil {
			return dir
		}
		parent := filepath.Dir(dir)
		if parent == dir {
			t.Fatal("go.mod not found")
		}
		dir = parent
	}
}

func spawnHas(sp proto.AOISpawn, id int64, name string) bool {
	for _, e := range sp.Entities {
		if e.ID == id && (name == "" || e.Name == name) {
			return true
		}
	}
	return false
}
