package net_test

import (
	"context"
	"io"
	"log/slog"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"
	"time"

	"mirserver/internal/conf"
	gamenet "mirserver/internal/net"
	"mirserver/internal/store"
)

func assertCrossOriginIsolation(t *testing.T, resp *http.Response) {
	t.Helper()
	if got := resp.Header.Get("Cross-Origin-Opener-Policy"); got != "same-origin" {
		t.Fatalf("COOP = %q, want same-origin", got)
	}
	if got := resp.Header.Get("Cross-Origin-Embedder-Policy"); got != "require-corp" {
		t.Fatalf("COEP = %q, want require-corp", got)
	}
}

func TestWebStaticMount(t *testing.T) {
	dir := t.TempDir()
	indexHTML := "<!doctype html><title>mu-web</title>"
	if err := os.WriteFile(filepath.Join(dir, "index.html"), []byte(indexHTML), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(dir, "index.js"), []byte("console.log('ok');\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	pck := make([]byte, 256)
	for i := range pck {
		pck[i] = byte(i)
	}
	if err := os.WriteFile(filepath.Join(dir, "index.pck"), pck, 0o644); err != nil {
		t.Fatal(err)
	}

	cfg := conf.Config{Listen: "127.0.0.1:0", WSPath: "/ws", HeartbeatTimeoutSec: 60}
	srv := gamenet.New(cfg, store.NewMemory(), slog.New(slog.NewTextHandler(io.Discard, nil)))
	srv.Mount("/", gamenet.WithCrossOriginIsolation(http.FileServer(http.Dir(dir))))
	addr, err := srv.Start()
	if err != nil {
		t.Fatal(err)
	}
	defer func() {
		shutdown, stop := context.WithTimeout(context.Background(), 3*time.Second)
		defer stop()
		_ = srv.Shutdown(shutdown)
	}()
	base := "http://" + addr

	// GET / → index.html
	resp, err := http.Get(base + "/")
	if err != nil {
		t.Fatal(err)
	}
	body, _ := io.ReadAll(resp.Body)
	resp.Body.Close()
	if resp.StatusCode != 200 {
		t.Fatalf("GET /: %d", resp.StatusCode)
	}
	if !strings.Contains(string(body), "mu-web") {
		t.Fatalf("GET / body = %q", body)
	}
	ct := resp.Header.Get("Content-Type")
	if !strings.HasPrefix(ct, "text/html") {
		t.Fatalf("GET / Content-Type = %q", ct)
	}
	assertCrossOriginIsolation(t, resp)

	// GET /index.js
	resp, err = http.Get(base + "/index.js")
	if err != nil {
		t.Fatal(err)
	}
	body, _ = io.ReadAll(resp.Body)
	resp.Body.Close()
	if resp.StatusCode != 200 {
		t.Fatalf("GET /index.js: %d", resp.StatusCode)
	}
	ct = resp.Header.Get("Content-Type")
	if !strings.HasPrefix(ct, "text/javascript") {
		t.Fatalf("GET /index.js Content-Type = %q", ct)
	}
	assertCrossOriginIsolation(t, resp)

	// Range request on .pck → 206 + exact 100 bytes
	req, err := http.NewRequest(http.MethodGet, base+"/index.pck", nil)
	if err != nil {
		t.Fatal(err)
	}
	req.Header.Set("Range", "bytes=0-99")
	resp, err = http.DefaultClient.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	body, _ = io.ReadAll(resp.Body)
	resp.Body.Close()
	if resp.StatusCode != http.StatusPartialContent {
		t.Fatalf("Range GET /index.pck: %d", resp.StatusCode)
	}
	if got := resp.Header.Get("Content-Range"); got != "bytes 0-99/256" {
		t.Fatalf("Content-Range = %q", got)
	}
	if len(body) != 100 {
		t.Fatalf("Range body len = %d", len(body))
	}
	for i := 0; i < 100; i++ {
		if body[i] != byte(i) {
			t.Fatalf("Range body[%d] = %d", i, body[i])
		}
	}
	assertCrossOriginIsolation(t, resp)

	// /healthz unchanged
	resp, err = http.Get(base + "/healthz")
	if err != nil {
		t.Fatal(err)
	}
	body, _ = io.ReadAll(resp.Body)
	resp.Body.Close()
	if resp.StatusCode != 200 || string(body) != "ok" {
		t.Fatalf("healthz: %d %q", resp.StatusCode, body)
	}
	// COOP/COEP apply only to the web FileServer mount, not /healthz.
	if got := resp.Header.Get("Cross-Origin-Opener-Policy"); got != "" {
		t.Fatalf("healthz COOP = %q, want empty", got)
	}
	if got := resp.Header.Get("Cross-Origin-Embedder-Policy"); got != "" {
		t.Fatalf("healthz COEP = %q, want empty", got)
	}

	// Path traversal must not escape the web dir.
	secret := filepath.Join(filepath.Dir(dir), "secret.txt")
	if err := os.WriteFile(secret, []byte("LEAK"), 0o644); err != nil {
		t.Fatal(err)
	}
	for _, path := range []string{
		"/../" + filepath.Base(secret),
		"/%2e%2e/" + filepath.Base(secret),
		"/..%2f" + filepath.Base(secret),
	} {
		resp, err = http.Get(base + path)
		if err != nil {
			t.Fatalf("%s: %v", path, err)
		}
		body, _ = io.ReadAll(resp.Body)
		resp.Body.Close()
		if resp.StatusCode == 200 && strings.Contains(string(body), "LEAK") {
			t.Fatalf("traversal %s leaked secret (status %d)", path, resp.StatusCode)
		}
		if resp.StatusCode != http.StatusNotFound && resp.StatusCode != http.StatusBadRequest && resp.StatusCode != http.StatusMovedPermanently && resp.StatusCode != http.StatusOK {
			// 301 from cleaned paths is ok; body must not be secret.
			_ = resp.StatusCode
		}
		if strings.Contains(string(body), "LEAK") {
			t.Fatalf("traversal %s returned secret in body (status %d)", path, resp.StatusCode)
		}
	}

	// Sanity: Content-Length on full pck matches.
	resp, err = http.Get(base + "/index.pck")
	if err != nil {
		t.Fatal(err)
	}
	body, _ = io.ReadAll(resp.Body)
	resp.Body.Close()
	if resp.StatusCode != 200 || len(body) != 256 {
		t.Fatalf("full pck: %d len=%d", resp.StatusCode, len(body))
	}
	if cl := resp.Header.Get("Content-Length"); cl != "" && cl != strconv.Itoa(256) {
		t.Fatalf("Content-Length = %q", cl)
	}
}

func TestWebStaticMissingDirDoesNotBreakHealthz(t *testing.T) {
	// Mirrors main: when the web dir is absent, do not Mount "/".
	missing := filepath.Join(t.TempDir(), "no-such-web")
	cfg := conf.Config{Listen: "127.0.0.1:0", WSPath: "/ws", HeartbeatTimeoutSec: 60}
	srv := gamenet.New(cfg, store.NewMemory(), slog.New(slog.NewTextHandler(io.Discard, nil)))
	if info, err := os.Stat(missing); err == nil && info.IsDir() {
		t.Fatal("expected missing dir")
	}
	// Intentionally skip Mount — server must still serve /healthz.
	addr, err := srv.Start()
	if err != nil {
		t.Fatal(err)
	}
	defer func() {
		shutdown, stop := context.WithTimeout(context.Background(), 3*time.Second)
		defer stop()
		_ = srv.Shutdown(shutdown)
	}()
	resp, err := http.Get("http://" + addr + "/healthz")
	if err != nil {
		t.Fatal(err)
	}
	body, _ := io.ReadAll(resp.Body)
	resp.Body.Close()
	if resp.StatusCode != 200 || string(body) != "ok" {
		t.Fatalf("healthz with missing web dir: %d %q", resp.StatusCode, body)
	}
	resp, err = http.Get("http://" + addr + "/")
	if err != nil {
		t.Fatal(err)
	}
	resp.Body.Close()
	if resp.StatusCode != http.StatusNotFound {
		t.Fatalf("GET / without mount: %d", resp.StatusCode)
	}
}
