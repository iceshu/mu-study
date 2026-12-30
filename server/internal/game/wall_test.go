package game

import (
	"encoding/json"
	"strings"
	"testing"
)

func TestWallRules(t *testing.T) {
	r, err := LoadWallRules(moduleRoot(t) + "/configs/wall.yaml")
	if err != nil {
		t.Fatal(err)
	}
	data, err := json.Marshal(r)
	if err != nil || strings.Contains(string(data), r.Blocked[0]) {
		t.Fatalf("wall rules expose moderation list: %s (%v)", data, err)
	}
	r.Blocked = nil
	if r.Validate() == nil {
		t.Fatal("empty moderation list accepted")
	}
}
