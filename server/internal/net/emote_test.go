package net_test

import (
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"testing"
	"time"

	"mirserver/internal/conf"
	"mirserver/internal/game"
	gamenet "mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestEmoteWire(t *testing.T) {
	ctx, cancel := context.WithTimeout(t.Context(), 15*time.Second)
	defer cancel()
	cfg := conf.Config{Listen: "127.0.0.1:0", WSPath: "/ws"}
	cfg.Normalize()
	maps, err := game.LoadMaps(cfg.Maps, moduleRoot(t))
	if err != nil {
		t.Fatal(err)
	}
	c, err := game.LoadEmotes("../../configs/emote.yaml")
	if err != nil {
		t.Fatal(err)
	}
	mem := store.NewMemory()
	logger := slog.New(slog.NewTextHandler(io.Discard, nil))
	srv := gamenet.New(cfg, mem, logger)
	realm, err := game.NewRealm(game.RealmOptions{Maps: maps, DefaultMap: cfg.DefaultMap, Accounts: srv.Accounts(), Players: mem, Log: logger, Emotes: c})
	if err != nil {
		t.Fatal(err)
	}
	defer realm.Stop()
	realm.Register(srv)
	addr, err := srv.Start()
	if err != nil {
		t.Fatal(err)
	}
	defer srv.Shutdown(ctx)
	a, b := dial(t, ctx, addr), dial(t, ctx, addr)
	defer a.CloseNow()
	defer b.CloseNow()
	ta, tb := loginUser(t, ctx, a, "emote_a"), loginUser(t, ctx, b, "emote_b")
	af, bf := readFrames(ctx, a), readFrames(ctx, b)
	wait := func(ch <-chan proto.Frame, cmd uint16) proto.Frame {
		return waitPred(t, ch, 3*time.Second, "emote", func(f proto.Frame) bool { return f.Cmd == cmd })
	}
	writeFrame(t, ctx, a, proto.CmdC2SEnterGame, 1, proto.EnterGameReq{Token: ta})
	writeFrame(t, ctx, b, proto.CmdC2SEnterGame, 1, proto.EnterGameReq{Token: tb})
	enter := decodeEnter(t, wait(af, proto.CmdS2CEnterGameResult)).body
	wait(bf, proto.CmdS2CEnterGameResult)
	if len(enter.Emotes) != 8 {
		t.Fatal("missing wheel")
	}
	for i, text := range []string{"forged", c.Wheel[0], c.Wheel[1]} {
		writeFrame(t, ctx, a, proto.CmdC2SChat, uint32(i+2), proto.ChatReq{Channel: "emote", Text: text})
	}
	for _, ch := range []<-chan proto.Frame{af, bf} {
		var m proto.ChatMsg
		if json.Unmarshal(wait(ch, proto.CmdS2CChat).Payload, &m) != nil || m.Channel != "emote" || m.FromID != enter.EntityID || m.Text != c.Wheel[0] {
			t.Fatalf("bad emote %+v", m)
		}
		assertNoCmd(t, ch, proto.CmdS2CChat, 150*time.Millisecond)
	}
	writeFrame(t, ctx, b, proto.CmdC2SChat, 5, proto.ChatReq{Channel: "world", Text: "SpamLink"})
	waitPred(t, bf, 2*time.Second, "filter", func(f proto.Frame) bool {
		var n proto.SysNotice
		return f.Cmd == proto.CmdS2CSysNotice && json.Unmarshal(f.Payload, &n) == nil && n.Kind == "chat_error"
	})
	assertNoCmd(t, af, proto.CmdS2CChat, time.Second)
	writeFrame(t, ctx, a, proto.CmdC2SChat, 6, proto.ChatReq{Channel: "phrase", Slot: 2, Text: "回来"})
	var ack proto.ChatMsg
	if json.Unmarshal(wait(af, proto.CmdS2CChat).Payload, &ack) != nil || ack.Channel != "phrase" || ack.Slot != 2 {
		t.Fatal(ack)
	}
	assertNoCmd(t, bf, proto.CmdS2CChat, 150*time.Millisecond)
	data, err := mem.LoadPlayer(ctx, enter.CharacterID)
	if err != nil || data.QuickPhrases[1] != "回来" {
		t.Fatalf("stored %v err %v", data.QuickPhrases, err)
	}
}
