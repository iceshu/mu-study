package game

import (
	"fmt"
	"path/filepath"
	"reflect"
	"testing"

	"mirserver/internal/conf"
)

func TestKalimaRealmAndSpawns(t *testing.T) {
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
		if m.ID == KalimaMapID {
			def = m
			foundDef = true
			break
		}
	}
	if !foundDef {
		t.Fatal("kalima missing from server.yaml")
	}
	if def.Name != KalimaName || def.MinLevel != KalimaMinLevel || def.Fee != KalimaFee {
		t.Fatalf("server.yaml entry %+v must match kalima.go constants", def)
	}
	if !reflect.DeepEqual(def.Safe, [][4]int{KalimaSafeZone}) {
		t.Fatalf("safe zone %+v want %v", def.Safe, KalimaSafeZone)
	}

	d := r.defs[KalimaMapID]
	if d.Instance || d.DirectEntryOnly || d.MinLevel != KalimaMinLevel || d.Fee != KalimaFee || !reflect.DeepEqual(d.Safe, [][4]int{KalimaSafeZone}) {
		t.Fatalf("definition %+v", d)
	}
	found := false
	for _, target := range r.teleportTargets("devias") {
		if target.MapID == KalimaMapID {
			found = target.Name == KalimaName && target.MinLevel == KalimaMinLevel && target.Fee == KalimaFee
		}
	}
	if !found {
		t.Fatal("missing/incorrect kalima teleport destination")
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

	// 定稿 2026-11-13（锚定灰熊队长 + 卡利马公式）: PC per-monster levels not found; 175-215 split across 7 normals, Boss at band top 215.
	// HP = round(9375×Lv/150); Boss HP = Lv×1000 (215000) — departs from linear. Combat from dungeon_guard/skeleton_king.
	levels := []int{175, 182, 188, 195, 202, 208, 215, 215}
	hp := []int{10938, 11375, 11750, 12188, 12625, 13000, 13438, 215000}
	resp := []int{30, 30, 30, 30, 30, 30, 30, 600}
	keys := []string{"aegis", "lord_centurion", "blood_soldier", "death_angel", "necron", "death_centurion", "schriker", "illusion_kundun"}
	names := []string{"守护者", "流浪百夫长", "血士兵", "死亡天使", "亡灵法师", "死亡百夫长", "尖啸者", "昆顿幻影"}
	pos := [][2]int{{16, 24}, {32, 24}, {48, 24}, {64, 24}, {16, 40}, {40, 40}, {64, 40}}
	want := []SpawnTpl{}
	minLevel := 9999
	for i := 0; i < 8; i++ {
		id := KalimaTplFirst + i
		m := c.Monsters[id]
		isBoss := id == KalimaBossTpl
		rank := "normal"
		if isBoss {
			rank = "boss"
		}
		if m.ID != "kalima_"+keys[i] || m.Name != names[i] || m.Level != levels[i] || m.HP != hp[i] || m.RespawnSec != resp[i] || m.Boss != isBoss || m.Rank != rank {
			t.Fatalf("template %+v", m)
		}
		if m.Level < minLevel {
			minLevel = m.Level
		}
		if isBoss {
			want = append(want, SpawnTpl{Map: KalimaMapID, TplID: id, X: 40, Y: 62, Count: 1, Radius: 0})
		} else {
			want = append(want, SpawnTpl{Map: KalimaMapID, TplID: id, X: pos[i][0], Y: pos[i][1], Count: 2, Radius: 2})
		}
	}
	if minLevel != KalimaMinLevel {
		t.Fatalf("entry level %d must equal lowest monster level %d", KalimaMinLevel, minLevel)
	}
	got := []SpawnTpl{}
	for _, s := range c.Spawns {
		if s.Map == KalimaMapID {
			got = append(got, s)
		}
	}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("spawns %+v want %+v", got, want)
	}
	w := r.World(KalimaMapID)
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
		if x != KalimaSpawnX || y != KalimaSpawnY || !w.inSafeZone(x, y) || !w.terrain.IsWalkable(x, y) {
			return fmt.Errorf("invalid safe arrival %d,%d", x, y)
		}
		t.Logf("Kalima: 7 groups x2 + boss = 15 live monsters; teleport Lv%d / %d, safe arrival (%d,%d)", KalimaMinLevel, KalimaFee, KalimaSpawnX, KalimaSpawnY)
		return nil
	})
}
