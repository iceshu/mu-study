package game

import (
	"fmt"
	"path/filepath"
	"reflect"
	"testing"

	"mirserver/internal/conf"
)

func TestCrywolfRealmAndSpawns(t *testing.T) {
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
		if m.ID == CrywolfMapID {
			def = m
			foundDef = true
			break
		}
	}
	if !foundDef {
		t.Fatal("crywolf missing from server.yaml")
	}
	if def.Name != CrywolfName || def.MinLevel != CrywolfMinLevel || def.Fee != CrywolfFee {
		t.Fatalf("server.yaml entry %+v must match crywolf.go constants", def)
	}
	if !reflect.DeepEqual(def.Safe, [][4]int{CrywolfSafeZone}) {
		t.Fatalf("safe zone %+v want %v", def.Safe, CrywolfSafeZone)
	}

	d := r.defs[CrywolfMapID]
	if d.Instance || d.DirectEntryOnly || d.MinLevel != CrywolfMinLevel || d.Fee != CrywolfFee || !reflect.DeepEqual(d.Safe, [][4]int{CrywolfSafeZone}) {
		t.Fatalf("definition %+v", d)
	}
	found := false
	for _, target := range r.teleportTargets("devias") {
		if target.MapID == CrywolfMapID {
			found = target.Name == CrywolfName && target.MinLevel == CrywolfMinLevel && target.Fee == CrywolfFee
		}
	}
	if !found {
		t.Fatal("missing/incorrect crywolf teleport destination")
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

	// Taiwan official table (regions_research.md); siege-time values and the ballista are excluded.
	levels := []int{97, 97, 97, 118, 132, 134, 123, 127, 134, 135, 135}
	hp := []int{45000, 45000, 45000, 110000, 140000, 164000, 120000, 123000, 95000, 1000000, 400000}
	resp := []int{20, 20, 20, 25, 30, 30, 25, 25, 30, 30, 600}
	keys := []string{"hammer_scout", "lance_scout", "bow_scout", "dark_werewolf", "dark_defender", "dark_sweeper", "hero_scout", "hero_werewolf", "dark_sorcerer", "dark_commander", "balgass"}
	names := []string{"刺锤侦察兵", "长矛侦察兵", "魔弓侦察兵", "暗黑血狼人", "暗黑防御者", "暗黑扫荡者", "英雄侦察兵", "英雄血狼人", "暗黑咒术师", "暗黑指挥官", "巴卡斯司令官"}
	pos := [][2]int{{16, 24}, {32, 24}, {48, 24}, {64, 24}, {16, 40}, {32, 40}, {48, 40}, {64, 40}, {24, 56}, {56, 56}}
	want := []SpawnTpl{}
	minLevel := 9999
	for i := 0; i < 11; i++ {
		id := CrywolfTplFirst + i
		m := c.Monsters[id]
		isBoss := id == CrywolfBossTpl
		rank := "normal"
		if isBoss {
			rank = "boss"
		}
		if m.ID != "crywolf_"+keys[i] || m.Name != names[i] || m.Level != levels[i] || m.HP != hp[i] || m.RespawnSec != resp[i] || m.Boss != isBoss || m.Rank != rank {
			t.Fatalf("template %+v", m)
		}
		if m.Level < minLevel {
			minLevel = m.Level
		}
		if isBoss {
			want = append(want, SpawnTpl{Map: CrywolfMapID, TplID: id, X: 40, Y: 66, Count: 1, Radius: 0})
		} else {
			want = append(want, SpawnTpl{Map: CrywolfMapID, TplID: id, X: pos[i][0], Y: pos[i][1], Count: 2, Radius: 2})
		}
	}
	if minLevel != CrywolfMinLevel {
		t.Fatalf("entry level %d must equal lowest monster level %d", CrywolfMinLevel, minLevel)
	}
	got := []SpawnTpl{}
	for _, s := range c.Spawns {
		if s.Map == CrywolfMapID {
			got = append(got, s)
		}
	}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("spawns %+v want %+v", got, want)
	}
	w := r.World(CrywolfMapID)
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
		if x != CrywolfSpawnX || y != CrywolfSpawnY || !w.inSafeZone(x, y) || !w.terrain.IsWalkable(x, y) {
			return fmt.Errorf("invalid safe arrival %d,%d", x, y)
		}
		t.Logf("Crywolf: 10 groups x2 + boss = 21 live monsters; teleport Lv%d / %d, safe arrival (%d,%d)", CrywolfMinLevel, CrywolfFee, CrywolfSpawnX, CrywolfSpawnY)
		return nil
	})
}
