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
	"nhooyr.io/websocket"
)

func TestPartyDungeonConfirmAndReconnect(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	cfg := conf.Config{Listen: "127.0.0.1:0", WSPath: "/ws", DefaultMap: "lorencia",
		Maps: []conf.MapDef{
			{ID: "lorencia", Path: "configs/maps/lorencia.tmj"},
			{ID: "devilsquare", Path: "configs/maps/devilsquare.tmj", Instance: true},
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
	logger := slog.New(slog.NewTextHandler(io.Discard, nil))
	mem := store.NewMemory()
	srv := gamenet.New(cfg, mem, logger)
	realm, err := game.NewRealm(game.RealmOptions{Maps: maps, DefaultMap: cfg.DefaultMap, Accounts: srv.Accounts(), Players: mem, Content: content, Log: logger})
	if err != nil {
		t.Fatal(err)
	}
	realm.Register(srv)
	defer realm.Stop()
	addr, err := srv.Start()
	if err != nil {
		t.Fatal(err)
	}
	defer srv.Shutdown(ctx)
	waitHealth(t, "http://"+addr+"/healthz")
	wait := func(ch <-chan proto.Frame, cmd uint16) proto.Frame {
		return waitPred(t, ch, 3*time.Second, "command", func(f proto.Frame) bool { return f.Cmd == cmd })
	}
	enter := func(conn *websocket.Conn, token, mid string) (<-chan proto.Frame, int64) {
		ch := readFrames(ctx, conn)
		writeFrame(t, ctx, conn, proto.CmdC2SEnterGame, 1, proto.EnterGameReq{Token: token})
		e := decodeEnter(t, wait(ch, proto.CmdS2CEnterGameResult)).body
		if !e.OK || e.MapID != mid {
			t.Fatalf("enter: %+v", e)
		}
		return ch, e.EntityID
	}
	state := func(ch <-chan proto.Frame, phase string) proto.DungeonState {
		var s proto.DungeonState
		f := wait(ch, proto.CmdS2CPartyDungeon)
		if json.Unmarshal(f.Payload, &s) != nil || s.Phase != phase {
			t.Fatalf("expected %s, got %s", phase, f.Payload)
		}
		return s
	}
	lead := dial(t, ctx, addr)
	defer lead.CloseNow()
	a, id := enter(lead, loginUser(t, ctx, lead, "captain"), "lorencia")
	var check int64
	send := func(conn *websocket.Conn, action string) {
		writeFrame(t, ctx, conn, proto.CmdC2SPartyDungeon, 4, proto.DungeonRequest{Action: action, Check: check})
	}
	send(lead, "open")
	if s := state(a, "lobby"); s.Msg == "" || s.Leader {
		t.Fatal("solo allowed")
	}
	mate := dial(t, ctx, addr)
	defer mate.CloseNow()
	token := loginUser(t, ctx, mate, "mate01")
	account, _, _ := srv.Accounts().LookupToken(token)
	day := time.Now().In(time.FixedZone("CST", 8*3600)).Format(time.DateOnly)
	if err := mem.SavePlayer(ctx, store.PlayerData{AccountID: account, Name: "mate01", Class: 1, Level: 30, Achievements: earnedLevelRewards(content, 30),
		MapID: "lorencia", X: 50, Y: 55, Gold: 5001, Dungeon: store.TowerProgress{Day: day, Used: 2}}); err != nil {
		t.Fatal(err)
	}
	b, target := enter(mate, token, "lorencia")
	writeFrame(t, ctx, lead, proto.CmdC2SPartyInvite, 2, proto.PartyInviteReq{TargetID: target})
	wait(b, proto.CmdS2CPartyInvite)
	writeFrame(t, ctx, mate, proto.CmdC2SPartyReply, 3, proto.PartyReplyReq{FromID: id, Accept: true})
	wait(a, proto.CmdS2CPartySync)
	send(lead, "open")
	prompt := state(a, "check")
	if prompt.Free != 2 || prompt.Fee != 0 || !prompt.Leader {
		t.Fatalf("leader quote %+v", prompt)
	}
	check = prompt.Check
	if s := state(b, "check"); s.Leader || s.Free != 0 || s.Fee != 5000 || s.Check != check {
		t.Fatalf("bad prompt %+v", s)
	}
	send(lead, "start")
	if state(a, "check").Msg == "" {
		t.Fatal("unconfirmed admission")
	}
	send(mate, "start")
	if state(b, "check").Msg == "" {
		t.Fatal("non-leader could start")
	}
	send(mate, "confirm")
	if s := state(b, "check"); s.Ready || s.Msg == "" {
		t.Fatal("accepted stale fee")
	}
	writeFrame(t, ctx, mate, proto.CmdC2SPartyDungeon, 5, proto.DungeonRequest{Action: "confirm", Check: check, Fee: 5000})
	if !state(b, "check").Ready {
		t.Fatal("not ready")
	}
	if !state(a, "check").Members[1].Ready {
		t.Fatal("leader missing confirmation")
	}
	send(lead, "start")
	wait(a, proto.CmdS2CMapChange)
	wait(b, proto.CmdS2CMapChange)
	if s := state(b, "run"); s.Wave != 1 || s.Remaining != 4 {
		t.Fatalf("wave %+v", s)
	}
	mate.Close(websocket.StatusNormalClosure, "rejoin")
	// A second connection must get the same live arena, not a fresh admission.
	again := dial(t, ctx, addr)
	defer again.CloseNow()
	ch, _ := enter(again, token, "devilsquare")
	state(ch, "run")
	send(again, "leave")
	wait(ch, proto.CmdS2CMapChange)
	send(again, "info")
	if state(ch, "lobby").Free != 0 {
		t.Fatal("lost entry count")
	}
	row, err := mem.LoadPlayer(ctx, account)
	if err != nil || row.Gold != 1 || row.Dungeon.Used != 3 {
		t.Fatalf("wrong debit on reconnect: gold=%d usage=%+v err=%v", row.Gold, row.Dungeon, err)
	}
}
