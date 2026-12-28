package game

import (
	"fmt"
	"path/filepath"
	"reflect"
	"testing"

	"mirserver/internal/conf"
)

func TestKanturuRealmAndSpawns(t *testing.T) {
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
		if m.ID == KanturuMapID {
			def = m
			foundDef = true
			break
		}
	}
	if !foundDef {
		t.Fatal("kanturu missing from server.yaml")
	}
	if def.Name != KanturuName || def.MinLevel != KanturuMinLevel || def.Fee != KanturuFee {
		t.Fatalf("server.yaml entry %+v must match kanturu.go constants", def)
	}
	if !reflect.DeepEqual(def.Safe, [][4]int{KanturuSafeZone}) {
		t.Fatalf("safe zone %+v want %v", def.Safe, KanturuSafeZone)
	}

	d := r.defs[KanturuMapID]
	if d.Instance || d.DirectEntryOnly || d.MinLevel != KanturuMinLevel || d.Fee != KanturuFee || !reflect.DeepEqual(d.Safe, [][4]int{KanturuSafeZone}) {
		t.Fatalf("definition %+v", d)
	}
	found := false
	for _, target := range r.teleportTargets("devias") {
		if target.MapID == KanturuMapID {
			found = target.Name == KanturuName && target.MinLevel == KanturuMinLevel && target.Fee == KanturuFee
		}
	}
	if !found {
		t.Fatal("missing/incorrect kanturu teleport destination")
	}
	const catalogSize = 109 // 1-59 map/event mobs + 60 world boss + 61-67 Dark Forest + 68-78 Crywolf + 79-87 Kanturu + 88-95 Kalima + 96-103 Karutan
	if len(c.Monsters) != catalogSize {
		t.Fatalf("catalog size %d want %d unique templates", len(c.Monsters), catalogSize)
	}
	for id := 1; id <= catalogSize; id++ {
		if c.Monsters[id].TplID != id {
			t.Fatalf("missing/colliding tpl %d", id)
		}
	}

	// 定稿 2026-11-13（锚定灰熊队长 + 坎特鲁公式）: PC per-monster levels not found; 135-175 split evenly.
	// HP = round(9375×Lv/150); normals from dungeon_guard Lv45 × (Lv/45); boss from skeleton_king Lv50 × (Lv/50); Boss HP = Lv×1000.
	levels := []int{135, 141, 146, 152, 158, 164, 169, 175, 175}
	hp := []int{8438, 8813, 9125, 9500, 9875, 10250, 10563, 10938, 175000}
	resp := []int{30, 30, 30, 30, 30, 30, 30, 30, 600}
	keys := []string{"splinter_wolf", "satyros", "iron_rider", "blade_hunter", "kentauros", "berserk", "gigantis", "genocider", "curse_lord"}
	names := []string{"分裂之狼", "萨蒂罗斯", "铁骑士", "刀锋猎手", "肯塔罗斯", "狂战士", "巨人", "屠杀者", "咒怨魔王"}
	pos := [][2]int{{16, 24}, {32, 24}, {48, 24}, {64, 24}, {16, 40}, {32, 40}, {48, 40}, {64, 40}}
	want := []SpawnTpl{}
	minLevel := 9999
	for i := 0; i < 9; i++ {
		id := KanturuTplFirst + i
		m := c.Monsters[id]
		isBoss := id == KanturuBossTpl
		rank := "normal"
		if isBoss {
			rank = "boss"
		}
		if m.ID != "kanturu_"+keys[i] || m.Name != names[i] || m.Level != levels[i] || m.HP != hp[i] || m.RespawnSec != resp[i] || m.Boss != isBoss || m.Rank != rank {
			t.Fatalf("template %+v", m)
		}
		if m.Level < minLevel {
			minLevel = m.Level
		}
		if isBoss {
			want = append(want, SpawnTpl{Map: KanturuMapID, TplID: id, X: 40, Y: 62, Count: 1, Radius: 0})
		} else {
			want = append(want, SpawnTpl{Map: KanturuMapID, TplID: id, X: pos[i][0], Y: pos[i][1], Count: 2, Radius: 2})
		}
	}
	if minLevel != KanturuMinLevel {
		t.Fatalf("entry level %d must equal lowest monster level %d", KanturuMinLevel, minLevel)
	}
	got := []SpawnTpl{}
	for _, s := range c.Spawns {
		if s.Map == KanturuMapID {
			got = append(got, s)
		}
	}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("spawns %+v want %+v", got, want)
	}
	w := r.World(KanturuMapID)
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
		if x != KanturuSpawnX || y != KanturuSpawnY || !w.inSafeZone(x, y) || !w.terrain.IsWalkable(x, y) {
			return fmt.Errorf("invalid safe arrival %d,%d", x, y)
		}
		t.Logf("Kanturu: 8 groups x2 + boss = 17 live monsters; teleport Lv%d / %d, safe arrival (%d,%d)", KanturuMinLevel, KanturuFee, KanturuSpawnX, KanturuSpawnY)
		return nil
	})
}
