package game

import (
	"fmt"
	"path/filepath"
	"reflect"
	"testing"

	"mirserver/internal/conf"
)

func TestKarutanRealmAndSpawns(t *testing.T) {
	root := moduleRoot(t)
	cfg, err := conf.Load(filepath.Join(root, "configs/server.yaml"))
	if err != nil {
		t.Fatal(err)
	}
	maps, err := LoadMaps(cfg.Maps, root)
	if err != nil {
		t.Fatal(err)
	}
	c, err := LoadContent(filepath.Join(root, "configs"))
	if err != nil {
		t.Fatal(err)
	}
	r, err := NewRealm(RealmOptions{Maps: maps, DefaultMap: cfg.DefaultMap, Content: c, Log: discardLog()})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(r.Stop)

	var def conf.MapDef
	foundDef := false
	for _, m := range cfg.Maps {
		if m.ID == KarutanMapID {
			def = m
			foundDef = true
			break
		}
	}
	if !foundDef {
		t.Fatal("karutan missing from server.yaml")
	}
	if def.Name != KarutanName || def.MinLevel != KarutanMinLevel || def.Fee != KarutanFee {
		t.Fatalf("server.yaml entry %+v must match karutan.go constants", def)
	}
	if !reflect.DeepEqual(def.Safe, [][4]int{KarutanSafeZone}) {
		t.Fatalf("safe zone %+v want %v", def.Safe, KarutanSafeZone)
	}

	d := r.defs[KarutanMapID]
	if d.Instance || d.DirectEntryOnly || d.MinLevel != KarutanMinLevel || d.Fee != KarutanFee || !reflect.DeepEqual(d.Safe, [][4]int{KarutanSafeZone}) {
		t.Fatalf("definition %+v", d)
	}
	found := false
	for _, target := range r.teleportTargets("darkforest") {
		if target.MapID == KarutanMapID {
			found = target.Name == KarutanName && target.MinLevel == KarutanMinLevel && target.Fee == KarutanFee
		}
	}
	if !found {
		t.Fatal("missing/incorrect karutan teleport destination from darkforest")
	}
	const catalogSize = 109 // 1-59 map/event + 60 world boss + 61-67 DF + 68-78 Crywolf + 79-87 Kanturu + 88-95 Kalima + 96-103 Karutan
	if len(c.Monsters) != catalogSize {
		t.Fatalf("catalog size %d want %d unique templates", len(c.Monsters), catalogSize)
	}
	for id := 1; id <= catalogSize; id++ {
		if c.Monsters[id].TplID != id {
			t.Fatalf("missing/colliding tpl %d", id)
		}
	}

	// 定稿 2026-11-13（锚定灰熊队长 + 卡利马公式）: PC levels 99/103/105/108/111/114/117/120 from plan §8; entry 170.
	// Band 170-215 split across 8 normals: Lv = round(170 + i×45/7), i=0..7. No boss.
	// HP = round(9375×Lv/150); combat from dungeon_guard Lv45 × (Lv/45); atk = damageMax.
	levels := []int{170, 176, 183, 189, 196, 202, 209, 215}
	hp := []int{10625, 11000, 11438, 11813, 12250, 12625, 13063, 13438}
	resp := []int{30, 30, 30, 30, 30, 30, 30, 30}
	keys := []string{"poisonous_scorpion", "bone_scorpion", "orkus", "golog", "crypta", "crypos", "condra", "nacondra"}
	names := []string{"剧毒勾尾蝎", "白骨勾尾蝎", "黑暗独角猿", "黑暗四臂猿", "金甲勇士", "黄蜂女王", "幽灵石巨人", "邪灵石巨人"}
	pos := [][2]int{{16, 24}, {32, 24}, {48, 24}, {64, 24}, {16, 40}, {40, 40}, {64, 40}, {40, 62}}
	want := []SpawnTpl{}
	minLevel := 9999
	for i := 0; i < 8; i++ {
		id := KarutanTplFirst + i
		m := c.Monsters[id]
		if m.ID != "karutan_"+keys[i] || m.Name != names[i] || m.Level != levels[i] || m.HP != hp[i] || m.RespawnSec != resp[i] || m.Boss || m.Rank != "normal" {
			t.Fatalf("template %+v", m)
		}
		if m.Level < minLevel {
			minLevel = m.Level
		}
		want = append(want, SpawnTpl{Map: KarutanMapID, TplID: id, X: pos[i][0], Y: pos[i][1], Count: 2, Radius: 2})
	}
	if minLevel != KarutanMinLevel {
		t.Fatalf("entry level %d must equal lowest monster level %d", KarutanMinLevel, minLevel)
	}
	got := []SpawnTpl{}
	for _, s := range c.Spawns {
		if s.Map == KarutanMapID {
			got = append(got, s)
		}
	}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("spawns %+v want %+v", got, want)
	}
	w := r.World(KarutanMapID)
	if w == nil {
		t.Fatal("missing shared world")
	}
	callWorld(t, w, func(w *World) error {
		if w.terrain.Width() != 80 || w.terrain.Height() != 80 {
			return fmt.Errorf("terrain must be 80x80")
		}
		for _, s := range got {
			for y := s.Y - s.Radius; y <= s.Y+s.Radius; y++ {
				for x := s.X - s.Radius; x <= s.X+s.Radius; x++ {
					if x < 0 || x >= 80 || y < 0 || y >= 80 || !w.terrain.IsWalkable(x, y) {
						return fmt.Errorf("spawn radius invalid %d,%d", x, y)
					}
				}
			}
		}
		counts := map[int]int{}
		for _, e := range w.entities {
			if e.Kind == "monster" {
				counts[e.TplID]++
			}
		}
		for _, s := range want {
			if counts[s.TplID] != s.Count {
				return fmt.Errorf("tpl %d entities %d want %d", s.TplID, counts[s.TplID], s.Count)
			}
		}
		x, y := w.terrain.Spawn()
		if x != KarutanSpawnX || y != KarutanSpawnY || !w.inSafeZone(x, y) || !w.terrain.IsWalkable(x, y) {
			return fmt.Errorf("invalid safe arrival %d,%d", x, y)
		}
		t.Logf("Karutan: 8 groups x2 = 16 live monsters; teleport Lv%d / %d, safe arrival (%d,%d)", KarutanMinLevel, KarutanFee, KarutanSpawnX, KarutanSpawnY)
		return nil
	})
}
