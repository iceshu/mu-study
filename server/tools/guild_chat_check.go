//go:build ignore

// guild_chat_check boots a local realm and verifies two websocket clients can
// create a guild and exchange channel="guild" chat (1013/1014). Run from server/:
//
//	go run tools/guild_chat_check.go
package main

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"os"
	"path/filepath"
	"time"

	"nhooyr.io/websocket"

	"mirserver/internal/conf"
	"mirserver/internal/game"
	gamenet "mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func main() {
	if err := run(); err != nil {
		fmt.Fprintf(os.Stderr, "FAIL: %v\n", err)
		os.Exit(1)
	}
	fmt.Println("PASS: guild create + two-client guild chat")
}

func run() error {
	ctx, cancel := context.WithTimeout(context.Background(), 45*time.Second)
	defer cancel()
	root, err := filepath.Abs(".")
	if err != nil {
		return err
	}
	cfg := conf.Config{Listen: "127.0.0.1:0", WSPath: "/ws", HeartbeatTimeoutSec: 60, DefaultMap: "lorencia",
		Maps: []conf.MapDef{{ID: "lorencia", Path: "configs/maps/lorencia.tmj"}}}
	cfg.Normalize()
	maps, err := game.LoadMaps(cfg.Maps, root)
	if err != nil {
		return err
	}
	db, err := store.OpenSQLite(ctx, filepath.Join(os.TempDir(), fmt.Sprintf("guild-chat-%d.db", time.Now().UnixNano())))
	if err != nil {
		return err
	}
	defer db.Close()
	logger := slog.New(slog.NewTextHandler(io.Discard, nil))
	srv := gamenet.New(cfg, db, logger)
	realm, err := game.NewRealm(game.RealmOptions{
		Maps: maps, DefaultMap: cfg.DefaultMap, Accounts: srv.Accounts(),
		Players: db, Guilds: db,
		GuildCfg: game.GuildConfig{MaxMembers: 50, CreateGold: 0, CreateLevel: 1},
		Log: logger,
	})
	if err != nil {
		return err
	}
	defer realm.Stop()
	realm.Register(srv)
	addr, err := srv.Start()
	if err != nil {
		return err
	}
	defer func() {
		sctx, scancel := context.WithTimeout(context.Background(), 3*time.Second)
		defer scancel()
		_ = srv.Shutdown(sctx)
	}()
	for i := 0; i < 50; i++ {
		resp, err := http.Get("http://" + addr + "/healthz")
		if err == nil {
			_ = resp.Body.Close()
			if resp.StatusCode == 200 {
				break
			}
		}
		time.Sleep(50 * time.Millisecond)
	}

	a, err := dialClient(ctx, addr)
	if err != nil {
		return err
	}
	defer a.close()
	b, err := dialClient(ctx, addr)
	if err != nil {
		return err
	}
	defer b.close()
	tokenA, err := a.login(ctx, "tool_a")
	if err != nil {
		return err
	}
	tokenB, err := b.login(ctx, "tool_b")
	if err != nil {
		return err
	}
	entA, err := a.enter(ctx, tokenA)
	if err != nil {
		return err
	}
	entB, err := b.enter(ctx, tokenB)
	if err != nil {
		return err
	}
	_, _ = a.waitCmd(ctx, 3*time.Second, proto.CmdS2CAOIspawn)
	_, _ = b.waitCmd(ctx, 3*time.Second, proto.CmdS2CAOIspawn)

	if err := a.send(ctx, proto.CmdC2SGuildCreate, 30, proto.GuildCreateReq{Name: "工具盟"}); err != nil {
		return err
	}
	f, err := a.waitCmd(ctx, 3*time.Second, proto.CmdS2CGuildResult)
	if err != nil {
		return err
	}
	var cres proto.GuildResult
	if err := json.Unmarshal(f.Payload, &cres); err != nil || !cres.OK {
		return fmt.Errorf("create: %+v raw=%s", cres, f.Payload)
	}
	if err := a.send(ctx, proto.CmdC2SGuildInvite, 31, proto.GuildInviteReq{TargetID: entB.EntityID}); err != nil {
		return err
	}
	if _, err := b.waitCmd(ctx, 3*time.Second, proto.CmdS2CGuildInvite); err != nil {
		return err
	}
	if err := b.send(ctx, proto.CmdC2SGuildReply, 32, proto.GuildReplyReq{FromID: entA.EntityID, Accept: true}); err != nil {
		return err
	}
	if f, err = b.waitCmd(ctx, 3*time.Second, proto.CmdS2CGuildResult); err != nil {
		return err
	}
	var rres proto.GuildResult
	if err := json.Unmarshal(f.Payload, &rres); err != nil || !rres.OK {
		return fmt.Errorf("reply: %+v", rres)
	}
	if err := a.send(ctx, proto.CmdC2SChat, 40, proto.ChatReq{Channel: "guild", Text: "hello-guild"}); err != nil {
		return err
	}
	f, err = b.waitCmd(ctx, 3*time.Second, proto.CmdS2CChat)
	if err != nil {
		return err
	}
	var chat proto.ChatMsg
	if err := json.Unmarshal(f.Payload, &chat); err != nil {
		return err
	}
	if chat.Channel != "guild" || chat.Text != "hello-guild" {
		return fmt.Errorf("chat %+v", chat)
	}
	return nil
}

type client struct {
	conn   *websocket.Conn
	frames <-chan proto.Frame
}

func dialClient(ctx context.Context, addr string) (*client, error) {
	conn, _, err := websocket.Dial(ctx, "ws://"+addr+"/ws", nil)
	if err != nil {
		return nil, err
	}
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
				continue
			}
			select {
			case ch <- f:
			default:
			}
		}
	}()
	return &client{conn: conn, frames: ch}, nil
}

func (c *client) close() { _ = c.conn.Close(websocket.StatusNormalClosure, "bye") }

func (c *client) send(ctx context.Context, cmd uint16, seq uint32, payload any) error {
	body, err := json.Marshal(payload)
	if err != nil {
		return err
	}
	frame, err := proto.Encode(cmd, seq, body)
	if err != nil {
		return err
	}
	return c.conn.Write(ctx, websocket.MessageBinary, frame)
}

func (c *client) waitCmd(ctx context.Context, timeout time.Duration, cmd uint16) (proto.Frame, error) {
	deadline := time.After(timeout)
	for {
		select {
		case <-ctx.Done():
			return proto.Frame{}, ctx.Err()
		case <-deadline:
			return proto.Frame{}, fmt.Errorf("timeout waiting %d", cmd)
		case f, ok := <-c.frames:
			if !ok {
				return proto.Frame{}, fmt.Errorf("conn closed waiting %d", cmd)
			}
			if f.Cmd == cmd {
				return f, nil
			}
		}
	}
}

func (c *client) login(ctx context.Context, user string) (string, error) {
	if err := c.send(ctx, proto.CmdC2SRegister, 1, proto.RegisterReq{Username: user, Password: "secret1"}); err != nil {
		return "", err
	}
	if _, err := c.waitCmd(ctx, 3*time.Second, proto.CmdS2CRegisterResult); err != nil {
		return "", err
	}
	if err := c.send(ctx, proto.CmdC2SLogin, 2, proto.LoginReq{Username: user, Password: "secret1"}); err != nil {
		return "", err
	}
	f, err := c.waitCmd(ctx, 3*time.Second, proto.CmdS2CLoginResult)
	if err != nil {
		return "", err
	}
	var lr proto.LoginResult
	if err := json.Unmarshal(f.Payload, &lr); err != nil || !lr.OK {
		return "", fmt.Errorf("login %s: %s", user, f.Payload)
	}
	return lr.Token, nil
}

func (c *client) enter(ctx context.Context, token string) (proto.EnterGameResult, error) {
	if err := c.send(ctx, proto.CmdC2SEnterGame, 10, proto.EnterGameReq{Token: token}); err != nil {
		return proto.EnterGameResult{}, err
	}
	f, err := c.waitCmd(ctx, 5*time.Second, proto.CmdS2CEnterGameResult)
	if err != nil {
		return proto.EnterGameResult{}, err
	}
	var er proto.EnterGameResult
	if err := json.Unmarshal(f.Payload, &er); err != nil || !er.OK {
		return proto.EnterGameResult{}, fmt.Errorf("enter: %s", f.Payload)
	}
	return er, nil
}
