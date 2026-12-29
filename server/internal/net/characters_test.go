package net_test

import (
	"context"
	"encoding/json"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestSelectLeaveAndDelete(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	addr, stop := bootSQLite(t, filepath.Join(t.TempDir(), "multi.db"))
	defer stop()
	conn := dial(t, ctx, addr)
	defer conn.CloseNow()
	reg := roundTrip(t, ctx, conn, proto.CmdC2SRegister, 1, proto.RegisterReq{Username: "multitest", Password: "secret1", EmptyRoster: true})
	var rr proto.RegisterResult
	if json.Unmarshal(reg.Payload, &rr) != nil || !rr.OK {
		t.Fatal(string(reg.Payload))
	}
	login := roundTrip(t, ctx, conn, proto.CmdC2SLogin, 2, proto.LoginReq{Username: "multitest", Password: "secret1"})
	var lr proto.LoginResult
	if json.Unmarshal(login.Payload, &lr) != nil || !lr.OK {
		t.Fatal(string(login.Payload))
	}
	frames := readFrames(ctx, conn)
	seq := uint32(2)
	call := func(cmd uint16, p any, ok bool) []store.Character {
		t.Helper()
		seq++
		writeFrame(t, ctx, conn, cmd, seq, p)
		f := waitPred(t, frames, 3*time.Second, "roster", func(f proto.Frame) bool { return f.Seq == seq && f.Cmd == cmd+1 })
		var r struct {
			OK          bool
			Characters  []store.Character
			Name        string
			Class       int
			CharacterID int64
		}
		if json.Unmarshal(f.Payload, &r) != nil || r.OK != ok {
			t.Fatal(string(f.Payload))
		}
		if cmd == 1005 && ok && r.CharacterID != p.(proto.EnterGameReq).CharacterID {
			t.Fatal(r)
		}
		return r.Characters
	}
	roster := func(action string, id int64, name, password string, slot, class int, ok bool) []store.Character {
		t.Helper()
		return call(1144, map[string]any{"action": action, "token": lr.Token, "id": id, "name": name, "password": password, "slot": slot, "class": class}, ok)
	}
	if len(roster("list", 0, "", "", 0, 0, true)) != 0 {
		t.Fatal("not empty")
	}
	roster("create", 0, "mage", "", 1, 77, false)
	roster("create", 0, "mage", "", 1, 2, true)
	rows := roster("create", 0, "knight", "", 2, 1, true)
	if len(rows) != 2 || rows[0].Power <= 0 || rows[0].Class != 2 {
		t.Fatal(rows)
	}
	id := rows[0].ID
	enter := func(id int64, ok bool) {
		t.Helper()
		call(1005, proto.EnterGameReq{Token: lr.Token, CharacterID: id}, ok)
	}
	enter(999, false)
	enter(id, true)
	roster("delete", id, "", "secret1", 0, 0, false)
	rows = roster("leave", 0, "", "", 0, 0, true)
	if rows[0].LastPlayed == 0 || rows[1].LastPlayed != 0 {
		t.Fatal(rows)
	}
	enter(rows[1].ID, true)
	roster("leave", 0, "", "", 0, 0, true)
	roster("delete", id, "", "wrongpw", 0, 0, false)
	rows = roster("delete", id, "", "secret1", 0, 0, true)
	if rows[0].DeleteAt <= time.Now().Unix() {
		t.Fatal(rows)
	}
	enter(id, false)
	roster("restore", id, "", "", 0, 0, true)
	enter(id, true)
}
