package conf

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func load(t *testing.T, body string) (Config, error) {
	t.Helper()
	path := filepath.Join(t.TempDir(), "server.yaml")
	if err := os.WriteFile(path, []byte(body), 0o644); err != nil {
		t.Fatal(err)
	}
	return Load(path)
}

func TestLoad(t *testing.T) {
	cfg, err := load(t, `listen: "127.0.0.1:18080"
wsPath: "/ws"
heartbeatTimeoutSec: 60
defaultMap: lorencia
maps:
  - {id: lorencia, path: configs/maps/lorencia.tmj, name: 勇者大陆}
  - {id: noria, path: configs/maps/noria.tmj, name: 仙踪林, minLevel: 10, fee: 500}
  - {id: bloodcastle, path: configs/maps/bloodcastle.tmj, instance: true}
`)
	if err != nil {
		t.Fatal(err)
	}
	if cfg.Listen != "127.0.0.1:18080" || cfg.WSPath != "/ws" || cfg.HeartbeatTimeoutSec != 60 {
		t.Fatalf("cfg = %+v", cfg)
	}
	noria, ok := cfg.Map("noria")
	if !ok || noria.MinLevel != 10 || noria.Fee != 500 || noria.Name != "仙踪林" {
		t.Fatalf("noria = %+v", noria)
	}
	if bc, _ := cfg.Map("bloodcastle"); !bc.Instance || bc.Name != "bloodcastle" {
		t.Fatalf("instance map = %+v", bc)
	}
}

func TestLoadDefaults(t *testing.T) {
	cfg, err := load(t, "{}\n")
	if err != nil {
		t.Fatal(err)
	}
	if cfg.Listen != "127.0.0.1:18080" || cfg.WSPath != "/ws" || cfg.HeartbeatTimeoutSec != 60 {
		t.Fatalf("defaults = %+v", cfg)
	}
	if cfg.DefaultMap != "newbie" || len(cfg.Maps) != 1 || cfg.Maps[0].Path != "configs/maps/newbie.tmj" {
		t.Fatalf("map defaults = %+v", cfg)
	}
}

func TestLoadRejectsBadMaps(t *testing.T) {
	cases := map[string]string{
		"unknown default":  "defaultMap: x\nmaps: [{id: a, path: a.tmj}]\n",
		"instance default": "defaultMap: a\nmaps: [{id: a, path: a.tmj, instance: true}]\n",
		"duplicate":        "maps: [{id: a, path: a.tmj}, {id: a, path: b.tmj}]\n",
		"no path":          "maps: [{id: a}]\n",
	}
	for name, body := range cases {
		if _, err := load(t, body); err == nil || !strings.Contains(err.Error(), "map") {
			t.Errorf("%s: err = %v", name, err)
		}
	}
}
