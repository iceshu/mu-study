package net_test

import (
	"context"
	"encoding/json"
	"fmt"
	"net"
	"os"
	"os/exec"
	"path/filepath"
	"testing"
	"time"

	"golang.org/x/crypto/bcrypt"
	"gopkg.in/yaml.v3"
	"mirserver/internal/conf"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

// Opt-in real executable smoke. All writes go to t.TempDir, listener is loopback.
// CALMNESS_BINARY_SMOKE=1 go test ./internal/net -run TestCalmnessBinarySmoke -v
func TestCalmnessBinarySmoke(t *testing.T) {
	if os.Getenv("CALMNESS_BINARY_SMOKE") != "1" {
		t.Skip("set CALMNESS_BINARY_SMOKE=1 for real binary smoke")
	}
	root := moduleRoot(t)
	dir := t.TempDir()
	bin := filepath.Join(dir, "server")
	build := exec.Command("go", "build", "-o", bin, "./cmd/server")
	build.Dir = root
	if b, err := build.CombinedOutput(); err != nil {
		t.Fatalf("build: %v %s", err, b)
	}
	cfg, err := conf.Load(filepath.Join(root, "configs/server.yaml"))
	if err != nil {
		t.Fatal(err)
	}
	cfg.Listen = "127.0.0.1:0"
	cfg.DBPath = filepath.Join(dir, "smoke.db")
	for i := range cfg.Maps {
		cfg.Maps[i].Path = filepath.Join(root, cfg.Maps[i].Path)
	}
	if err := os.Mkdir(filepath.Join(dir, "configs"), 0700); err != nil {
		t.Fatal(err)
	}
	entries, err := os.ReadDir(filepath.Join(root, "configs"))
	if err != nil {
		t.Fatal(err)
	}
	for _, entry := range entries {
		if !entry.IsDir() && entry.Name() != "server.yaml" {
			b, err := os.ReadFile(filepath.Join(root, "configs", entry.Name()))
			if err != nil {
				t.Fatal(err)
			}
			if err = os.WriteFile(filepath.Join(dir, "configs", entry.Name()), b, 0600); err != nil {
				t.Fatal(err)
			}
		}
	}
	// Reserve a loopback port, then release it just before starting the executable.
	// Startup failure (including a port race) is reported rather than contacting another service.
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	cfg.Listen = listener.Addr().String()
	listener.Close()
	b, err := yaml.Marshal(cfg)
	if err != nil {
		t.Fatal(err)
	}
	if err = os.WriteFile(filepath.Join(dir, "configs/server.yaml"), b, 0600); err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	defer cancel()
	db, err := store.OpenSQLite(ctx, cfg.DBPath)
	if err != nil {
		t.Fatal(err)
	}
	hash, err := bcrypt.GenerateFromPassword([]byte("smoke-only"), bcrypt.MinCost)
	if err != nil {
		t.Fatal(err)
	}
	for i := 0; i < 10; i++ {
		name := fmt.Sprintf("calmness_%d", i)
		acc, err := db.Create(ctx, name, string(hash), 1)
		if err != nil {
			t.Fatal(err)
		}
		x, y := 18+(i%3)*22, 24+(i/3)*16
		if i == 9 {
			x, y = 40, 70
		}
		if err = db.SavePlayer(ctx, store.PlayerData{AccountID: acc.ID, Name: name, Class: 1, Level: 400, MapID: "calmness", X: x, Y: y}); err != nil {
			t.Fatal(err)
		}
	}
	if err = db.Close(); err != nil {
		t.Fatal(err)
	}
	logFile, err := os.Create(filepath.Join(dir, "server.log"))
	if err != nil {
		t.Fatal(err)
	}
	defer logFile.Close()
	cmd := exec.CommandContext(ctx, bin)
	cmd.Dir = dir
	cmd.Stdout = logFile
	cmd.Stderr = logFile
	// No inherited admin token; this is an isolated throwaway local database.
	cmd.Env = []string{"PATH=" + os.Getenv("PATH")}
	if err = cmd.Start(); err != nil {
		t.Fatal(err)
	}
	defer func() {
		_ = cmd.Process.Signal(os.Interrupt)
		if err := cmd.Wait(); err != nil {
			logBytes, _ := os.ReadFile(logFile.Name())
			t.Errorf("binary exit: %v\n%s", err, logBytes)
		}
	}()
	waitHealth(t, "http://"+cfg.Listen+"/healthz")
	for i := 0; i < 10; i++ {
		conn := dial(t, ctx, cfg.Listen)
		f := roundTrip(t, ctx, conn, proto.CmdC2SLogin, 1, proto.LoginReq{Username: fmt.Sprintf("calmness_%d", i), Password: "smoke-only"})
		var login proto.LoginResult
		if err = json.Unmarshal(f.Payload, &login); err != nil || !login.OK {
			t.Fatalf("login %s", f.Payload)
		}
		frames := readFrames(ctx, conn)
		writeFrame(t, ctx, conn, proto.CmdC2SEnterGame, 2, proto.EnterGameReq{Token: login.Token})
		enter := decodeEnter(t, waitPred(t, frames, 5*time.Second, "enter calmness", func(f proto.Frame) bool { return f.Cmd == proto.CmdS2CEnterGameResult })).body
		if !enter.OK || enter.MapID != "calmness" {
			t.Fatalf("enter %+v", enter)
		}
		spawn := waitPred(t, frames, 5*time.Second, "calmness monster AOI", func(f proto.Frame) bool {
			if f.Cmd != proto.CmdS2CAOIspawn {
				return false
			}
			var a proto.AOISpawn
			if json.Unmarshal(f.Payload, &a) != nil {
				return false
			}
			for _, e := range a.Entities {
				if e.Kind == "monster" && e.TplID == 41+i && e.MaxHP > 0 {
					return true
				}
			}
			return false
		})
		t.Logf("direct enter calmness at %d,%d: tpl %d visible (AOI %d bytes)", enter.X, enter.Y, 41+i, len(spawn.Payload))
		conn.CloseNow()
	}
}
