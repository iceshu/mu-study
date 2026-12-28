package net_test

import (
	"bytes"
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/conf"
	"mirserver/internal/game"
	gamenet "mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

// Actual loopback WS register/login/enter/talk verifies AOI delivery to old
// and new neighbors, not just catalog mutation. No external host is contacted.
func TestAdminNPCLiveWS(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	root := moduleRoot(t)
	cfg, err := conf.Load(filepath.Join(root, "configs/server.yaml"))
	if err != nil {
		t.Fatal(err)
	}
	cfg.Listen = "127.0.0.1:0"
	c, err := game.LoadContent(filepath.Join(root, "configs"))
	if err != nil {
		t.Fatal(err)
	}
	maps, err := game.LoadMaps(cfg.Maps, root)
	if err != nil {
		t.Fatal(err)
	}
	srv := gamenet.New(cfg, store.NewMemory(), slog.New(slog.NewTextHandler(io.Discard, nil)))
	r, err := game.NewRealm(game.RealmOptions{Maps: maps, DefaultMap: cfg.DefaultMap, Content: c, Accounts: srv.Accounts(), Log: slog.New(slog.NewTextHandler(io.Discard, nil))})
	if err != nil {
		t.Fatal(err)
	}
	defer r.Stop()
	r.Register(srv)
	dir := t.TempDir()
	path := filepath.Join(dir, "npcs.yaml")
	original, err := os.ReadFile(filepath.Join(root, "configs/npcs.yaml"))
	if err != nil {
		t.Fatal(err)
	}
	os.WriteFile(path, original, 0600)
	admin := r.AdminHandler("local-test", path)
	srv.Mount("/admin/", admin)
	addr, err := srv.Start()
	if err != nil {
		t.Fatal(err)
	}
	defer func() {
		shutdown, stop := context.WithTimeout(context.Background(), 3*time.Second)
		defer stop()
		srv.Shutdown(shutdown)
	}()
	conn := dial(t, ctx, addr)
	token := loginUser(t, ctx, conn, "npc_live_local")
	frames := readFrames(ctx, conn)
	writeFrame(t, ctx, conn, proto.CmdC2SEnterGame, 10, proto.EnterGameReq{Token: token})
	entered := decodeEnter(t, waitPred(t, frames, 3*time.Second, "enter", func(f proto.Frame) bool { return f.Cmd == proto.CmdS2CEnterGameResult }))
	if !entered.body.OK {
		t.Fatal(entered.body)
	}
	// Exercise the normal movement protocol before talking.
	writeFrame(t, ctx, conn, proto.CmdC2SMove, 11, proto.MoveReq{Path: []proto.Point{{X: entered.body.X, Y: entered.body.Y}, {X: entered.body.X + 1, Y: entered.body.Y}}})
	moveFrame := waitPred(t, frames, 3*time.Second, "move", func(f proto.Frame) bool { return f.Cmd == proto.CmdS2CMoveResult && f.Seq == 11 })
	var moved proto.MoveResult
	if err := json.Unmarshal(moveFrame.Payload, &moved); err != nil || !moved.OK {
		t.Fatalf("move %+v: %v", moved, err)
	}
	// Also verify the generic HTTP mount through the actual listener.
	resp, err := http.Get("http://" + addr + "/admin/api/npcs")
	if err != nil {
		t.Fatal(err)
	}
	resp.Body.Close()
	if resp.StatusCode != 401 {
		t.Fatal(resp.StatusCode)
	}
	mutate := func(method string, n game.NpcTpl) {
		t.Helper()
		var b bytes.Buffer
		json.NewEncoder(&b).Encode(n)
		req := httptest.NewRequest(method, "/admin/api/npcs", &b)
		req.Header.Set("Authorization", "Bearer local-test")
		out := httptest.NewRecorder()
		admin.ServeHTTP(out, req)
		if out.Code != 200 {
			t.Fatalf("%s: %d %s", method, out.Code, out.Body.String())
		}
	}
	n, _ := c.LookupNPC(1)
	n.Map = entered.body.MapID
	n.X, n.Y = entered.body.X+1, entered.body.Y
	n.Name = "在线测试铁匠"
	n.Dialog = []string{"服务器实时对话", "第二行中文"}
	mutate("PUT", n)
	spawn := waitPred(t, frames, 3*time.Second, "nearby NPC spawn", func(f proto.Frame) bool {
		if f.Cmd != proto.CmdS2CAOIspawn {
			return false
		}
		var s proto.AOISpawn
		json.Unmarshal(f.Payload, &s)
		for _, e := range s.Entities {
			if e.TplID == n.ID {
				return true
			}
		}
		return false
	})
	var s proto.AOISpawn
	json.Unmarshal(spawn.Payload, &s)
	var entityID int64
	for _, e := range s.Entities {
		if e.TplID == n.ID {
			entityID = e.ID
		}
	}
	talk := func(seq uint32) {
		t.Helper()
		writeFrame(t, ctx, conn, proto.CmdC2SNpcTalk, seq, proto.NpcTalkReq{NpcID: n.ID})
		f := waitPred(t, frames, 3*time.Second, "dialog", func(f proto.Frame) bool { return f.Cmd == proto.CmdS2CNpcDialog && f.Seq == seq })
		var d proto.NpcDialog
		json.Unmarshal(f.Payload, &d)
		if !d.OK || d.NpcID != n.ID || len(d.Text) != 2 || d.Text[0] != n.Dialog[0] {
			t.Fatalf("dialog %+v", d)
		}
	}
	talk(21)
	waitGone := func() {
		t.Helper()
		waitPred(t, frames, 3*time.Second, "old neighbor despawn", func(f proto.Frame) bool {
			if f.Cmd != proto.CmdS2CAOIDespawn {
				return false
			}
			var gone proto.AOIDespawn
			json.Unmarshal(f.Payload, &gone)
			for _, id := range gone.IDs {
				if id == entityID {
					return true
				}
			}
			return false
		})
	}
	waitSameSpawn := func() {
		t.Helper()
		fresh := waitSpawn(t, frames, entityID, 3*time.Second)
		for _, e := range fresh.Entities {
			if e.ID == entityID && e.Name != n.Name {
				t.Fatalf("stale spawn %+v", e)
			}
		}
	}
	n.Name = "重命名铁匠"
	n.Dialog[0] = "修改后在线内容"
	mutate("PUT", n)
	waitGone()
	waitSameSpawn()
	talk(22)
	// Move outside the player's 9-grid, then back. Reuse the same entity ID.
	farFound := false
	for _, m := range maps {
		if m.Def.ID != n.Map {
			continue
		}
		for y := 0; y < 100 && !farFound; y++ {
			for x := 0; x < 100; x++ {
				if (x/16-entered.body.X/16 > 1 || entered.body.X/16-x/16 > 1 || y/16-entered.body.Y/16 > 1 || entered.body.Y/16-y/16 > 1) && m.Terrain.IsWalkable(x, y) {
					n.X, n.Y = x, y
					farFound = true
					break
				}
			}
		}
	}
	if !farFound {
		t.Fatal("no distant walkable tile")
	}
	mutate("PUT", n)
	waitGone()
	n.X, n.Y = entered.body.X+1, entered.body.Y
	mutate("PUT", n)
	waitSameSpawn()
	talk(23)
	mutate("DELETE", game.NpcTpl{ID: n.ID})
	waitGone()
	writeFrame(t, ctx, conn, proto.CmdC2SNpcTalk, 24, proto.NpcTalkReq{NpcID: n.ID})
	f := waitPred(t, frames, 3*time.Second, "deleted talk", func(f proto.Frame) bool { return f.Cmd == proto.CmdS2CNpcDialog && f.Seq == 24 })
	var deleted proto.NpcDialog
	json.Unmarshal(f.Payload, &deleted)
	if deleted.OK {
		t.Fatal("deleted NPC still talks")
	}
}
