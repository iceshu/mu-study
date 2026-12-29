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

// TestGuildChannelTwoClients: create → invite → accept → mutual guild chat.
func TestGuildChannelTwoClients(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	t.Cleanup(cancel)

	cfg := conf.Config{Listen: "127.0.0.1:0", WSPath: "/ws", HeartbeatTimeoutSec: 60, DefaultMap: "lorencia",
		Maps: []conf.MapDef{{ID: "lorencia", Path: "configs/maps/lorencia.tmj"}, {ID: "loren", Path: "configs/maps/loren.tmj"}}}
	cfg.Normalize()
	maps, err := game.LoadMaps(cfg.Maps, moduleRoot(t))
	if err != nil {
		t.Fatal(err)
	}
	db, err := store.OpenSQLite(context.Background(), filepath.Join(t.TempDir(), "guild-chat.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	logger := slog.New(slog.NewTextHandler(io.Discard, nil))
	war, err := game.LoadGuildWarConfig(filepath.Join(moduleRoot(t), "configs/guild_war.yaml"))
	if err != nil {
		t.Fatal(err)
	}
	war.Manual = true
	srv := gamenet.New(cfg, db, logger)
	realm, err := game.NewRealm(game.RealmOptions{
		Maps: maps, DefaultMap: cfg.DefaultMap, Accounts: srv.Accounts(),
		Players: db, Guilds: db, GuildWar: war,
		GuildCfg: game.GuildConfig{MaxMembers: 50, CreateGold: 0, CreateLevel: 1},
		Log:      logger,
	})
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
	bConn := dial(t, ctx, addr)
	tokenA := loginUser(t, ctx, aConn, "guild_a")
	tokenB := loginUser(t, ctx, bConn, "guild_b")
	aFrames := readFrames(ctx, aConn)
	bFrames := readFrames(ctx, bConn)

	writeFrame(t, ctx, aConn, proto.CmdC2SEnterGame, 10, proto.EnterGameReq{Token: tokenA})
	aEnter := decodeEnter(t, waitPred(t, aFrames, 5*time.Second, "A enter", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CEnterGameResult
	}))
	if !aEnter.body.OK {
		t.Fatalf("A enter %+v", aEnter.body)
	}
	writeFrame(t, ctx, bConn, proto.CmdC2SEnterGame, 20, proto.EnterGameReq{Token: tokenB})
	bEnter := decodeEnter(t, waitPred(t, bFrames, 5*time.Second, "B enter", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CEnterGameResult
	}))
	if !bEnter.body.OK {
		t.Fatalf("B enter %+v", bEnter.body)
	}
	_ = waitSpawn(t, aFrames, bEnter.body.EntityID, 3*time.Second)
	_ = waitSpawn(t, bFrames, aEnter.body.EntityID, 3*time.Second)

	enterWar := map[string]string{"action": "enter"}
	writeFrame(t, ctx, aConn, proto.CmdC2SGuildWar, 29, enterWar)
	denied := waitPred(t, aFrames, 3*time.Second, "solo denied", func(f proto.Frame) bool { return f.Cmd == proto.CmdS2CGuildWar && f.Seq == 29 })
	var state struct {
		Msg          string
		Inside, Open bool
		Allies       []int64
	}
	if json.Unmarshal(denied.Payload, &state) != nil || state.Msg == "" || state.Inside {
		t.Fatalf("solo: %s", denied.Payload)
	}
	writeFrame(t, ctx, aConn, proto.CmdC2SGuildCreate, 30, proto.GuildCreateReq{Name: "双人盟"})
	aCreate := waitPred(t, aFrames, 3*time.Second, "create", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CGuildResult && f.Seq == 30
	})
	var createRes proto.GuildResult
	if err := json.Unmarshal(aCreate.Payload, &createRes); err != nil || !createRes.OK {
		t.Fatalf("create %+v raw=%s", createRes, aCreate.Payload)
	}

	writeFrame(t, ctx, aConn, proto.CmdC2SGuildInvite, 31, proto.GuildInviteReq{TargetID: bEnter.body.EntityID})
	aInvite := waitPred(t, aFrames, 3*time.Second, "invite result", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CGuildResult && f.Seq == 31
	})
	var inviteRes proto.GuildResult
	if err := json.Unmarshal(aInvite.Payload, &inviteRes); err != nil || !inviteRes.OK {
		t.Fatalf("invite %+v raw=%s", inviteRes, aInvite.Payload)
	}
	bInvite := waitPred(t, bFrames, 3*time.Second, "invite push", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CGuildInvite
	})
	var inv proto.GuildInvite
	if err := json.Unmarshal(bInvite.Payload, &inv); err != nil || inv.FromID != aEnter.body.EntityID || inv.GuildName != "双人盟" {
		t.Fatalf("invite push %+v", inv)
	}

	writeFrame(t, ctx, bConn, proto.CmdC2SGuildReply, 32, proto.GuildReplyReq{FromID: aEnter.body.EntityID, Accept: true})
	bReply := waitPred(t, bFrames, 3*time.Second, "reply", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CGuildResult && f.Seq == 32
	})
	var replyRes proto.GuildResult
	if err := json.Unmarshal(bReply.Payload, &replyRes); err != nil || !replyRes.OK {
		t.Fatalf("reply %+v raw=%s", replyRes, bReply.Payload)
	}

	writeFrame(t, ctx, aConn, proto.CmdC2SChat, 40, proto.ChatReq{Channel: "guild", Text: "盟内-A"})
	bChat := waitPred(t, bFrames, 3*time.Second, "B recv guild chat", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CChat
	})
	var chatAB proto.ChatMsg
	if err := json.Unmarshal(bChat.Payload, &chatAB); err != nil {
		t.Fatal(err)
	}
	if chatAB.Channel != "guild" || chatAB.Text != "盟内-A" || chatAB.FromID != aEnter.body.EntityID {
		t.Fatalf("B chat %+v", chatAB)
	}
	aEcho := waitPred(t, aFrames, 3*time.Second, "A recv own guild chat", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CChat
	})
	var chatAA proto.ChatMsg
	if err := json.Unmarshal(aEcho.Payload, &chatAA); err != nil || chatAA.Text != "盟内-A" || chatAA.Channel != "guild" {
		t.Fatalf("A echo %+v", chatAA)
	}

	writeFrame(t, ctx, bConn, proto.CmdC2SChat, 41, proto.ChatReq{Channel: "guild", Text: "盟内-B"})
	aChat := waitPred(t, aFrames, 3*time.Second, "A recv B guild chat", func(f proto.Frame) bool {
		if f.Cmd != proto.CmdS2CChat {
			return false
		}
		var m proto.ChatMsg
		_ = json.Unmarshal(f.Payload, &m)
		return m.Text == "盟内-B"
	})
	var chatBA proto.ChatMsg
	if err := json.Unmarshal(aChat.Payload, &chatBA); err != nil || chatBA.Channel != "guild" || chatBA.FromID != bEnter.body.EntityID {
		t.Fatalf("A got B chat %+v", chatBA)
	}
	writeFrame(t, ctx, aConn, proto.CmdC2SGuildWar, 42, enterWar)
	writeFrame(t, ctx, bConn, proto.CmdC2SGuildWar, 43, enterWar)
	match := waitPred(t, aFrames, 5*time.Second, "shared guild war", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CGuildWar && json.Unmarshal(f.Payload, &state) == nil && state.Open && state.Inside && len(state.Allies) == 2
	})
	t.Logf("war state: %s", match.Payload)
}
