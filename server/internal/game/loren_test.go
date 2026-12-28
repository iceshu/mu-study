package game

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"reflect"
	"testing"

	"mirserver/internal/conf"
)

func TestLorenRealmAndSpawns(t *testing.T) {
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
		if m.ID == LorenMapID {
			def = m
			foundDef = true
			break
		}
	}
	if !foundDef {
		t.Fatal("loren missing from server.yaml")
	}
	if def.Name != LorenName || def.MinLevel != LorenMinLevel || def.Fee != LorenFee {
		t.Fatalf("server.yaml entry %+v must match loren.go constants", def)
	}
	if !reflect.DeepEqual(def.Safe, [][4]int{LorenSafeZone}) {
		t.Fatalf("safe zone %+v want %v", def.Safe, LorenSafeZone)
	}

	d := r.defs[LorenMapID]
	if d.Instance || d.DirectEntryOnly || d.MinLevel != LorenMinLevel || d.Fee != LorenFee || !reflect.DeepEqual(d.Safe, [][4]int{LorenSafeZone}) {
		t.Fatalf("definition %+v", d)
	}
	found := false
	for _, target := range r.teleportTargets("darkforest") {
		if target.MapID == LorenMapID {
			found = target.Name == LorenName && target.MinLevel == LorenMinLevel && target.Fee == LorenFee
		}
	}
	if !found {
		t.Fatal("missing/incorrect loren teleport destination from darkforest")
	}
	const catalogSize = 109 // 1-103 existing templates + 104-109 Loren
	if len(c.Monsters) != catalogSize {
		t.Fatalf("catalog size %d want %d unique templates", len(c.Monsters), catalogSize)
	}
	for id := 1; id <= catalogSize; id++ {
		if c.Monsters[id].TplID != id {
			t.Fatalf("missing/colliding tpl %d", id)
		}
	}

	// Final half-up stats anchored on dungeon_guard / kanturu_curse_lord.
	if len(c.Spawns) != 152 {
		t.Fatalf("spawn groups %d want 152", len(c.Spawns))
	}
	want := []SpawnTpl{}
	{
		m := c.Monsters[104]
		if m.ID != "loren_axe_warrior" || m.Name != "巨斧战士" || m.Level != 75 || m.HP != 4688 || m.Atk != 183 || m.Def != 57 || m.DamageMin != 153 || m.DamageMax != 183 || m.Exp != 450 || m.GoldMin != 100 || m.GoldMax != 200 || m.AttackRate != 347 || m.DefenseRate != 80 || m.RespawnSec != 30 || m.Boss != false || m.Rank != "normal" {
			t.Fatalf("template %+v", m)
		}
		want = append(want, SpawnTpl{Map: LorenMapID, TplID: 104, X: 22, Y: 24, Count: 2, Radius: 2})
	}
	{
		m := c.Monsters[105]
		if m.ID != "loren_lizard_warrior" || m.Name != "冷血变异者" || m.Level != 78 || m.HP != 4875 || m.Atk != 191 || m.Def != 59 || m.DamageMin != 159 || m.DamageMax != 191 || m.Exp != 468 || m.GoldMin != 104 || m.GoldMax != 208 || m.AttackRate != 360 || m.DefenseRate != 83 || m.RespawnSec != 30 || m.Boss != false || m.Rank != "normal" {
			t.Fatalf("template %+v", m)
		}
		want = append(want, SpawnTpl{Map: LorenMapID, TplID: 105, X: 56, Y: 28, Count: 2, Radius: 2})
	}
	{
		m := c.Monsters[106]
		if m.ID != "loren_poison_golem" || m.Name != "毒巨魔" || m.Level != 84 || m.HP != 5250 || m.Atk != 205 || m.Def != 63 || m.DamageMin != 172 || m.DamageMax != 205 || m.Exp != 504 || m.GoldMin != 112 || m.GoldMax != 224 || m.AttackRate != 388 || m.DefenseRate != 89 || m.RespawnSec != 30 || m.Boss != false || m.Rank != "normal" {
			t.Fatalf("template %+v", m)
		}
		want = append(want, SpawnTpl{Map: LorenMapID, TplID: 106, X: 24, Y: 38, Count: 2, Radius: 2})
	}
	{
		m := c.Monsters[107]
		if m.ID != "loren_queen_bee" || m.Name != "嗜血蜂后" || m.Level != 92 || m.HP != 5750 || m.Atk != 225 || m.Def != 70 || m.DamageMin != 188 || m.DamageMax != 225 || m.Exp != 552 || m.GoldMin != 123 || m.GoldMax != 245 || m.AttackRate != 425 || m.DefenseRate != 98 || m.RespawnSec != 30 || m.Boss != false || m.Rank != "normal" {
			t.Fatalf("template %+v", m)
		}
		want = append(want, SpawnTpl{Map: LorenMapID, TplID: 107, X: 56, Y: 44, Count: 2, Radius: 2})
	}
	{
		m := c.Monsters[108]
		if m.ID != "loren_fire_golem" || m.Name != "熔岩巨魔" || m.Level != 102 || m.HP != 6375 || m.Atk != 249 || m.Def != 77 || m.DamageMin != 209 || m.DamageMax != 249 || m.Exp != 612 || m.GoldMin != 136 || m.GoldMax != 272 || m.AttackRate != 471 || m.DefenseRate != 108 || m.RespawnSec != 30 || m.Boss != false || m.Rank != "normal" {
			t.Fatalf("template %+v", m)
		}
		want = append(want, SpawnTpl{Map: LorenMapID, TplID: 108, X: 26, Y: 54, Count: 2, Radius: 2})
	}
	{
		m := c.Monsters[109]
		if m.ID != "loren_erohim" || m.Name != "炼狱魔王" || m.Level != 128 || m.HP != 128000 || m.Atk != 372 || m.Def != 108 || m.DamageMin != 307 || m.DamageMax != 372 || m.Exp != 10240 || m.GoldMin != 2560 || m.GoldMax != 5120 || m.AttackRate != 591 || m.DefenseRate != 136 || m.RespawnSec != 600 || m.Boss != true || m.Rank != "boss" {
			t.Fatalf("template %+v", m)
		}
		want = append(want, SpawnTpl{Map: LorenMapID, TplID: 109, X: 40, Y: 66, Count: 1, Radius: 0})
	}
	got := []SpawnTpl{}
	for _, s := range c.Spawns {
		if s.Map == LorenMapID {
			got = append(got, s)
		}
	}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("spawns %+v want %+v", got, want)
	}
	w := r.World(LorenMapID)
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
					if x < 0 || x >= 80 || y < 0 || y >= 80 || !w.terrain.IsWalkable(x, y) || w.inSafeZone(x, y) {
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
		if x != LorenSpawnX || y != LorenSpawnY || !w.inSafeZone(x, y) || !w.terrain.IsWalkable(x, y) {
			return fmt.Errorf("invalid safe arrival %d,%d", x, y)
		}
		t.Logf("Loren: 6 groups = 11 live monsters; teleport Lv%d / %d, safe arrival (%d,%d)", LorenMinLevel, LorenFee, LorenSpawnX, LorenSpawnY)
		return nil
	})
}

// Use exact integer half-up arithmetic, including the .5 HP/rate cases,
// rather than deriving expectations from the duplicated finalized table.
func TestLorenStatFormulasAndClientTable(t *testing.T) {
	c := loadTestContent(t)
	data, err := os.ReadFile(filepath.Join(moduleRoot(t), "../client/godot/assets/loren_region.json"))
	if err != nil {
		t.Fatal(err)
	}
	var region struct {
		StatsSource struct {
			FinalStats []map[string]any `json:"finalStats"`
		} `json:"statsSource"`
		Monsters []map[string]any `json:"monsters"`
	}
	if err := json.Unmarshal(data, &region); err != nil {
		t.Fatal(err)
	}
	if len(region.StatsSource.FinalStats) != 6 || len(region.Monsters) != 6 {
		t.Fatal("client must document all six finalized templates and models")
	}
	halfUp := func(n, d int) int { return (2*n + d) / (2 * d) }
	for id := LorenTplFirst; id <= LorenTplLast; id++ {
		m := c.Monsters[id]
		base, denominator := c.Monsters[22], 45
		wantHP := halfUp(9375*m.Level, 150)
		if m.Boss {
			base, denominator = c.Monsters[87], 175
			wantHP = m.Level * 1000
		}
		want := map[string]int{
			"hp": wantHP, "def": halfUp(base.Def*m.Level, denominator),
			"damageMin":  halfUp(base.DamageMin*m.Level, denominator),
			"damageMax":  halfUp(base.DamageMax*m.Level, denominator),
			"exp":        halfUp(base.Exp*m.Level, denominator),
			"goldMin":    halfUp(base.GoldMin*m.Level, denominator),
			"goldMax":    halfUp(base.GoldMax*m.Level, denominator),
			"attackRate": halfUp(462*m.Level, 100), "defenseRate": halfUp(106*m.Level, 100),
		}
		want["atk"] = want["damageMax"]
		if m.Boss {
			want["atk"] = halfUp(base.Atk*m.Level, denominator)
		}
		got := map[string]int{"hp": m.HP, "atk": m.Atk, "def": m.Def, "damageMin": m.DamageMin, "damageMax": m.DamageMax, "exp": m.Exp, "goldMin": m.GoldMin, "goldMax": m.GoldMax, "attackRate": m.AttackRate, "defenseRate": m.DefenseRate}
		for key, expected := range want {
			previewKey := key
			if key == "def" {
				previewKey = "defense"
			}
			if got[key] != expected || region.StatsSource.FinalStats[id-LorenTplFirst][key] != float64(expected) || region.Monsters[id-LorenTplFirst][previewKey] != float64(expected) {
				t.Errorf("tpl %d %s must match half-up formula %d in server and both client tables", id, key, expected)
			}
		}
		model, ok := region.Monsters[id-LorenTplFirst]["model"].(string)
		if !ok || model == "" {
			t.Fatalf("tpl %d missing reused GLB path", id)
		}
		timing := c.Monsters[96]
		if m.Boss {
			timing = c.Monsters[87]
		}
		if m.AggroRange != timing.AggroRange || m.Speed != timing.Speed || m.RespawnSec != timing.RespawnSec || !reflect.DeepEqual(m.Drops, timing.Drops) {
			t.Errorf("tpl %d timing/drops differ from anchor tpl %d", id, timing.TplID)
		}
	}
}
