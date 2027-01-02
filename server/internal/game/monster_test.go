package game

import (
	"fmt"
	"math/rand/v2"
	"testing"
	"time"
)

const catalogSize = 110 // through Loren (109) + timed golden goblin

func TestLoadContentStats(t *testing.T) {
	c := loadTestContent(t)
	m1 := c.Monsters[1]
	if m1.ID != "spider" || m1.Name != "蜘蛛" || m1.HP != 30 || m1.Atk != 7 || m1.DamageMin != 4 || m1.DamageMax != 7 || m1.Def != 1 || m1.Exp != 2 || m1.AggroRange != 6 || m1.RespawnSec != 10 {
		t.Fatalf("spider %+v", m1)
	}
	m2 := c.Monsters[2]
	if m2.HP != 55 || m2.Atk != 12 || m2.Def != 2 || m2.Exp != 6 || m2.AggroRange != 6 || m2.Speed != 5 || m2.RespawnSec != 15 {
		t.Fatalf("budge %+v", m2)
	}
	m3 := c.Monsters[3]
	if m3.HP != 120 || m3.Atk != 20 || m3.Def != 6 || m3.Exp != 15 || m3.AggroRange != 7 || m3.Speed != 4 || m3.RespawnSec != 20 {
		t.Fatalf("bull %+v", m3)
	}
	if c.Exp.ToNext(1) != 2 || c.Exp.ToNext(2) != 7 || c.Exp.ToNext(3) != 15 || c.Exp.ToNext(60) != 9845 {
		t.Fatalf("exp %d %d %d %d", c.Exp.ToNext(1), c.Exp.ToNext(2), c.Exp.ToNext(3), c.Exp.ToNext(60))
	}
	if c.Items[101].Type != "hp" || c.Items[101].Amount != 50 || c.Items[102].Type != "mp" || c.Items[102].Amount != 50 {
		t.Fatalf("potions %+v %+v", c.Items[101], c.Items[102])
	}
	basic := c.Skills[0]
	if basic.Range != 1 || basic.CDMs != 600 || basic.MP != 0 || basic.Mult != 1 || basic.AOE {
		t.Fatalf("basic %+v", basic)
	}
	fire := c.Skills[101]
	if fire.Range != 1 || fire.CDMs != 8000 || fire.MP != 10 || fire.Mult != 2 || fire.AOE {
		t.Fatalf("fire %+v", fire)
	}
	arc := c.Skills[102]
	if arc.Range != 2 || arc.CDMs != 5000 || arc.MP != 8 || arc.Mult < 1.19 || arc.Mult > 1.21 || !arc.AOE {
		t.Fatalf("arc %+v", arc)
	}
	per := map[int]int{}
	for _, s := range c.Spawns {
		per[s.TplID]++
	}
	if per[1] < 3 || per[1] > 5 || per[2] < 3 || per[2] > 5 || per[3] < 3 || per[3] > 5 {
		t.Fatalf("spawn groups %+v", per)
	}
}

// Timed events and wild mounts can tick before the test callback. Count only
// members of the persistent spawn groups under test.
func countSpawnMembers(w *World) int {
	n := 0
	for _, e := range w.entities {
		if e.Kind == "monster" && !e.Dead && e.SpawnIdx >= 0 {
			n++
		}
	}
	return n
}

func TestSpawnCountAndRespawn(t *testing.T) {
	w := newLorenciaWorld(t)
	want := 0
	for _, s := range w.content.Spawns {
		if s.Map == "lorencia" {
			want += s.Count
		}
	}
	callWorld(t, w, func(w *World) error {
		if alive := countSpawnMembers(w); alive != want {
			return fmt.Errorf("alive %d, want %d", alive, want)
		}
		// Noria's goblins and Devias' foxes belong to their own worlds.
		if w.countTpl(9) != 0 || w.countTpl(14) != 0 {
			return fmt.Errorf("other maps' monsters spawned in lorencia")
		}
		dummy := findAt(w, 1, 50, 68)
		if dummy == nil || dummy.HP != 30 || dummy.MaxHP != 30 || dummy.Roam != 0 {
			return fmt.Errorf("pinned spider missing or wrong stats")
		}
		if findAt(w, 2, 36, 84) == nil || findAt(w, 3, 22, 70) == nil {
			return fmt.Errorf("pinned anchors missing")
		}
		now := time.Unix(1_700_000_000, 0)
		before := w.countTpl(1)
		oldID := dummy.ID
		w.killMonster(dummy, nil, now)
		if w.countTpl(1) != before-1 {
			return fmt.Errorf("after kill %d, want %d", w.countTpl(1), before-1)
		}
		w.tickRespawn(now.Add(9 * time.Second))
		if w.countTpl(1) != before-1 {
			return fmt.Errorf("respawned early")
		}
		w.tickRespawn(now.Add(10 * time.Second))
		if w.countTpl(1) != before {
			return fmt.Errorf("after respawn %d, want %d", w.countTpl(1), before)
		}
		born := findAt(w, 1, 50, 68)
		if born == nil || born.ID == oldID || born.HP != 30 {
			return fmt.Errorf("respawned dummy id=%v old=%d", idOrZero(born), oldID)
		}

		dropNow := time.Unix(1_700_000_100, 0)
		w.drops[999] = &Drop{ID: 999, TplID: 101, Count: 1, X: 32, Y: 32, Expire: dropNow.Add(60 * time.Second)}
		w.tickDrops(dropNow.Add(59 * time.Second))
		if w.drops[999] == nil {
			return fmt.Errorf("drop expired early")
		}
		w.tickDrops(dropNow.Add(60 * time.Second))
		if w.drops[999] != nil {
			return fmt.Errorf("drop still on the ground")
		}
		return nil
	})
}

func TestChaseAroundWallAndLeash(t *testing.T) {
	w := newCombatWorld(t)
	content := loadTestContent(t)
	callWorld(t, w, func(w *World) error {
		w.content = content
		blocked := &Entity{ID: 1, Kind: "monster", TplID: 2, X: 23, Y: 32, Speed: 4, HomeX: 23, HomeY: 32, SpawnIdx: -1, HP: 80, MaxHP: 80, Atk: 8}
		w.entities[blocked.ID] = blocked
		w.grid.Add(blocked.ID, blocked.X, blocked.Y)
		w.chaseStep(blocked, &Entity{ID: 2, X: 30, Y: 32, Kind: "player"})
		if len(blocked.Path) < 2 {
			return fmt.Errorf("no path around the wall, len=%d", len(blocked.Path))
		}
		for _, p := range blocked.Path {
			if p.X >= 24 && p.X <= 28 && p.Y >= 24 && p.Y <= 40 {
				return fmt.Errorf("path enters the wall at %d,%d", p.X, p.Y)
			}
		}
		if blocked.Path[1].X == 24 && blocked.Path[1].Y == 32 {
			return fmt.Errorf("greedy stepped into the wall")
		}

		open := &Entity{ID: 3, Kind: "monster", TplID: 2, X: 33, Y: 32, Speed: 4, SpawnIdx: -1}
		w.chaseStep(open, &Entity{ID: 4, X: 36, Y: 32, Kind: "player"})
		if len(open.Path) != 2 || open.Path[1].X != 34 || open.Path[1].Y != 32 {
			return fmt.Errorf("greedy path len=%d", len(open.Path))
		}

		orc := &Entity{
			ID: 5, Kind: "monster", TplID: 2, X: 48, Y: 32, Speed: 4,
			HomeX: 40, HomeY: 32, HP: 10, MaxHP: 80, Atk: 8, AI: aiChase, TargetID: 6, SpawnIdx: -1,
		}
		player := &Entity{ID: 6, Kind: "player", X: 53, Y: 32, HP: 100, MaxHP: 100}
		w.entities[orc.ID] = orc
		w.entities[player.ID] = player
		w.grid.Add(orc.ID, orc.X, orc.Y)
		w.tickMonster(orc, time.Unix(1_700_000_000, 0))
		if orc.AI != aiReturn || orc.HP != orc.MaxHP || orc.TargetID != 0 || len(orc.Path) < 2 {
			return fmt.Errorf("leash ai=%d hp=%d target=%d path=%d", orc.AI, orc.HP, orc.TargetID, len(orc.Path))
		}
		return nil
	})
}

func TestMonsterDamageBand(t *testing.T) {
	w := newCombatWorld(t)
	callWorld(t, w, func(w *World) error {
		w.content = loadTestContent(t)
		spider := &Entity{Kind: "monster", TplID: 1}
		bare := &Entity{Kind: "player"}
		seen := map[int]int{}
		for i := 0; i < 200; i++ {
			d := monsterStrikeDamage(w, spider, bare)
			if d < 4 || d > 7 {
				return fmt.Errorf("roll %d", d)
			}
			seen[d]++
		}
		if len(seen) != 4 {
			return fmt.Errorf("band %v", seen)
		}
		armored := &Entity{Def: 30}
		for i := 0; i < 20; i++ {
			if d := monsterStrikeDamage(w, spider, armored); d != 1 {
				return fmt.Errorf("armored %d", d)
			}
		}
		return nil
	})
}
func TestRoamPhaseStagger(t *testing.T) {
	w := newCombatWorld(t)
	callWorld(t, w, func(w *World) error {
		w.content = loadTestContent(t)
		// alwaysLow collapses every rollIntn to 0; need a real stream for stagger.
		w.rnd = rand.New(rand.NewPCG(42, 17))
		now := time.Unix(1_700_000_000, 0)
		seen := map[time.Duration]int{}
		for i := 0; i < 24; i++ {
			e := w.spawnMonster(1, 32+i%4, 32+i/4, -1, 3)
			if e == nil {
				return fmt.Errorf("spawn %d nil", i)
			}
			if e.NextIdle.IsZero() {
				return fmt.Errorf("spawn %d missing NextIdle", i)
			}
			// Spawn stamps time.Now(); bucket absolute deadlines so packs diverge.
			bucket := e.NextIdle.UnixMilli() / 50
			seen[time.Duration(bucket)*50*time.Millisecond]++
		}
		if len(seen) < 4 {
			return fmt.Errorf("first-step phases too clustered: %v", seen)
		}
		// Idle cadence itself must jitter; fixed 2s would keep packs in lockstep.
		waits := map[time.Duration]int{}
		for i := 0; i < 40; i++ {
			waits[w.nextIdleAt(now).Sub(now).Truncate(100*time.Millisecond)]++
		}
		if len(waits) < 3 {
			return fmt.Errorf("nextIdleAt too uniform: %v", waits)
		}
		// Return-home must mint a fresh clock, not leave NextIdle zero/shared.
		mob := &Entity{
			ID: 99, Kind: "monster", TplID: 1, X: 32, Y: 32,
			HomeX: 32, HomeY: 32, Roam: 3, Speed: 4, AI: aiReturn,
			HP: 10, MaxHP: 30,
		}
		w.tickReturn(mob, now)
		if mob.AI != aiIdle || mob.NextIdle.IsZero() || !mob.NextIdle.After(now) {
			return fmt.Errorf("return→idle NextIdle=%v ai=%d", mob.NextIdle, mob.AI)
		}
		return nil
	})
}

func idOrZero(e *Entity) int64 {
	if e == nil {
		return 0
	}
	return e.ID
}

func findAt(w *World, tpl, x, y int) *Entity {
	for _, e := range w.entities {
		if e != nil && e.Kind == "monster" && e.TplID == tpl && e.X == x && e.Y == y && !e.Dead {
			return e
		}
	}
	return nil
}
