package net_test

import (
	"context"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"strings"
	"testing"
	"time"

	"nhooyr.io/websocket"

	"mirserver/internal/conf"
	gamenet "mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestRegisterLoginHeartbeat(t *testing.T) {
	logger := slog.New(slog.NewTextHandler(io.Discard, nil))
	cfg := conf.Config{Listen: "127.0.0.1:0", WSPath: "/ws", HeartbeatTimeoutSec: 60}
	srv := gamenet.New(cfg, store.NewMemory(), logger)
	addr, err := srv.Start()
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
		defer cancel()
		if err := srv.Shutdown(ctx); err != nil {
			t.Errorf("shutdown: %v", err)
		}
	})

	waitHealth(t, "http://"+addr+"/healthz")

	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	defer cancel()
	conn, _, err := websocket.Dial(ctx, "ws://"+addr+"/ws", nil)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = conn.CloseNow() })

	const password = "secret1"

	reg := roundTrip(t, ctx, conn, proto.CmdC2SRegister, 1, proto.RegisterReq{
		Username: "hero_1", Password: password,
	})
	rr := assertRegister(t, reg, true, "ok", password)
	if rr.AccountID <= 0 {
		t.Fatalf("accountId %d", rr.AccountID)
	}

	dup := roundTrip(t, ctx, conn, proto.CmdC2SRegister, 2, proto.RegisterReq{
		Username: "hero_1", Password: password,
	})
	dupRes := assertRegister(t, dup, false, "username already exists", password)
	if dupRes.AccountID != 0 {
		t.Fatalf("dup accountId %d", dupRes.AccountID)
	}

	login := roundTrip(t, ctx, conn, proto.CmdC2SLogin, 3, proto.LoginReq{
		Username: "hero_1", Password: password,
	})
	lr := assertLogin(t, login, true, "ok", password)
	if lr.AccountID != rr.AccountID {
		t.Fatalf("login accountId %d want %d", lr.AccountID, rr.AccountID)
	}
	if len(lr.Token) != 64 {
		t.Fatalf("token length %d", len(lr.Token))
	}
	if _, err := hex.DecodeString(lr.Token); err != nil {
		t.Fatal("token is not hex")
	}

	bad := roundTrip(t, ctx, conn, proto.CmdC2SLogin, 4, proto.LoginReq{
		Username: "hero_1", Password: "wrongpass",
	})
	badRes := assertLogin(t, bad, false, "invalid credentials", "wrongpass")
	if badRes.Token != "" || badRes.AccountID != 0 {
		t.Fatalf("failed login leaked token/account")
	}

	hb := roundTrip(t, ctx, conn, proto.CmdHeartbeat, 5, struct{}{})
	if hb.Cmd != proto.CmdHeartbeat {
		t.Fatalf("heartbeat cmd %d", hb.Cmd)
	}
	var hbBody map[string]any
	if err := json.Unmarshal(hb.Payload, &hbBody); err != nil {
		t.Fatal(err)
	}
	if len(hbBody) != 0 {
		t.Fatalf("heartbeat payload %s", hb.Payload)
	}

	unknown := roundTrip(t, ctx, conn, 4242, 6, map[string]any{"x": 1})
	if unknown.Cmd != 4242|proto.CmdErrorFlag {
		t.Fatalf("unknown cmd response %d", unknown.Cmd)
	}
	var er proto.ErrorResult
	if err := json.Unmarshal(unknown.Payload, &er); err != nil {
		t.Fatal(err)
	}
	if er.OK || er.Msg != "unknown cmd" {
		t.Fatalf("unknown result ok=%v msg=%s", er.OK, er.Msg)
	}
}

func roundTrip(t *testing.T, ctx context.Context, conn *websocket.Conn, cmd uint16, seq uint32, payload any) proto.Frame {
	t.Helper()
	body, err := json.Marshal(payload)
	if err != nil {
		t.Fatal(err)
	}
	frame, err := proto.Encode(cmd, seq, body)
	if err != nil {
		t.Fatal(err)
	}
	writeCtx, cancel := context.WithTimeout(ctx, 5*time.Second)
	err = conn.Write(writeCtx, websocket.MessageBinary, frame)
	cancel()
	if err != nil {
		t.Fatal(err)
	}
	readCtx, readCancel := context.WithTimeout(ctx, 15*time.Second)
	defer readCancel()
	typ, data, err := conn.Read(readCtx)
	if err != nil {
		t.Fatal(err)
	}
	if typ != websocket.MessageBinary {
		t.Fatalf("message type %v", typ)
	}
	got, err := proto.Decode(data)
	if err != nil {
		t.Fatal(err)
	}
	if got.Seq != seq {
		t.Fatalf("seq %d want %d", got.Seq, seq)
	}
	return got
}

func assertRegister(t *testing.T, f proto.Frame, wantOK bool, wantMsg, password string) proto.RegisterResult {
	t.Helper()
	if f.Cmd != proto.CmdS2CRegisterResult {
		t.Fatalf("cmd %d", f.Cmd)
	}
	if strings.Contains(string(f.Payload), password) {
		t.Fatal("register response leaked password")
	}
	var rr proto.RegisterResult
	if err := json.Unmarshal(f.Payload, &rr); err != nil {
		t.Fatal(err)
	}
	if rr.OK != wantOK || rr.Msg != wantMsg {
		t.Fatalf("ok=%v msg=%s accountId=%d", rr.OK, rr.Msg, rr.AccountID)
	}
	return rr
}

func assertLogin(t *testing.T, f proto.Frame, wantOK bool, wantMsg, password string) proto.LoginResult {
	t.Helper()
	if f.Cmd != proto.CmdS2CLoginResult {
		t.Fatalf("cmd %d", f.Cmd)
	}
	if strings.Contains(string(f.Payload), password) {
		t.Fatal("login response leaked password")
	}
	var lr proto.LoginResult
	if err := json.Unmarshal(f.Payload, &lr); err != nil {
		t.Fatal(err)
	}
	if lr.OK != wantOK || lr.Msg != wantMsg {
		t.Fatalf("ok=%v msg=%s accountId=%d tokenLen=%d", lr.OK, lr.Msg, lr.AccountID, len(lr.Token))
	}
	return lr
}

func TestPingEcho(t *testing.T) {
	logger := slog.New(slog.NewTextHandler(io.Discard, nil))
	cfg := conf.Config{Listen: "127.0.0.1:0", WSPath: "/ws", HeartbeatTimeoutSec: 60}
	srv := gamenet.New(cfg, store.NewMemory(), logger)
	addr, err := srv.Start()
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
		defer cancel()
		if err := srv.Shutdown(ctx); err != nil {
			t.Errorf("shutdown: %v", err)
		}
	})

	waitHealth(t, "http://"+addr+"/healthz")

	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	conn, _, err := websocket.Dial(ctx, "ws://"+addr+"/ws", nil)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = conn.CloseNow() })

	const sentMS int64 = 1700000123456
	start := time.Now()
	got := roundTrip(t, ctx, conn, proto.CmdC2SPing, 42, sentMS)
	rtt := time.Since(start)
	if got.Cmd != proto.CmdS2CPong {
		t.Fatalf("pong cmd %d want %d", got.Cmd, proto.CmdS2CPong)
	}
	var echoed int64
	if err := json.Unmarshal(got.Payload, &echoed); err != nil {
		t.Fatalf("payload %s: %v", got.Payload, err)
	}
	if echoed != sentMS {
		t.Fatalf("echoed %d want %d (payload %s)", echoed, sentMS, got.Payload)
	}
	// Same bytes back, not a re-encoded wrapper object.
	if string(got.Payload) != "1700000123456" {
		t.Fatalf("payload rewritten: %s", got.Payload)
	}
	t.Logf("local ping RTT %s", rtt)

	// Object payloads are also echoed unchanged (no world / no login required).
	raw := json.RawMessage(`{"t":99}`)
	got2 := roundTrip(t, ctx, conn, proto.CmdC2SPing, 43, raw)
	if got2.Cmd != proto.CmdS2CPong {
		t.Fatalf("object pong cmd %d", got2.Cmd)
	}
	if string(got2.Payload) != string(raw) {
		t.Fatalf("object payload %s want %s", got2.Payload, raw)
	}
}

func waitHealth(t *testing.T, url string) {
	t.Helper()
	client := &http.Client{Timeout: time.Second}
	deadline := time.Now().Add(3 * time.Second)
	var last error
	for time.Now().Before(deadline) {
		resp, err := client.Get(url)
		if err != nil {
			last = err
			time.Sleep(20 * time.Millisecond)
			continue
		}
		body, readErr := io.ReadAll(resp.Body)
		resp.Body.Close()
		if readErr == nil && resp.StatusCode == http.StatusOK && string(body) == "ok" {
			return
		}
		last = fmt.Errorf("status=%d body=%q err=%v", resp.StatusCode, body, readErr)
		time.Sleep(20 * time.Millisecond)
	}
	t.Fatalf("healthz: %v", last)
}
