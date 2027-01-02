package game

import (
	"fmt"
	"math/rand"
	"path/filepath"
	"testing"
	"time"
)

func TestDamageFormula(t *testing.T) {
	if applyDamageFormula(40, 1, 10, 0) != 30 || applyDamageFormula(40, 1, 10, 10) != 40 {
		t.Fatalf("atk 40 def 10 range got %d..%d", applyDamageFormula(40, 1, 10, 0), applyDamageFormula(40, 1, 10, 10))
	}
	if applyDamageFormula(0, 1, 50, 0) != 1 || applyDamageFormula(10, 2, 100, 5) != 1 {
		t.Fatal("damage floor is 1")
	}
	if applyDamageFormula(100, 1, 90, 0) != 10 {
		t.Fatal("high atk must break high def")
	}
	if applyDamageFormula(10, 1.2, 0, 0) != 12 || applyDamageFormula(10, 2, 0, 0) != 20 {
		t.Fatal("skill multiplier")
	}

	r := rand.New(rand.NewSource(1))
	seen := map[int]bool{}
	for i := 0; i < 200; i++ {
		d := computeDamage(40, 1, 10, r)
		if d < 30 || d > 40 {
			t.Fatalf("roll %d outside [30,40]", d)
		}
		seen[d] = true
	}
	if len(seen) < 2 {
		t.Fatal("variance never moved")
	}
	if computeDamage(0, 1, 0, r) != 1 {
		t.Fatal("atk 0")
	}
}

func TestTryAttackRangeAndCooldown(t *testing.T) {
	w := newCombatWorld(t)
	content := loadTestContent(t)
	now := time.Unix(1_700_000_000, 0)
	callWorld(t, w, func(w *World) error {
		w.content = content
		player := &Entity{ID: 1, Name: "hero", X: 32, Y: 32, Kind: "player", SpawnIdx: -1}
		initPlayer(player)
		near := &Entity{ID: 2, Kind: "monster", TplID: 1, X: 33, Y: 32, HP: 30, MaxHP: 30, SpawnIdx: -1}
		far := &Entity{ID: 3, Kind: "monster", TplID: 1, X: 32, Y: 43, HP: 30, MaxHP: 30, SpawnIdx: -1}
		for _, e := range []*Entity{player, near, far} {
			w.entities[e.ID] = e
			w.grid.Add(e.ID, e.X, e.Y)
		}
		if ok, msg, _, _ := w.tryAttack(player, far.ID, 0, now); ok || msg != "out of range" || far.HP != 30 {
			return fmt.Errorf("far attack ok=%v msg=%s hp=%d", ok, msg, far.HP)
		}
		if len(player.SkillCD) != 0 || player.MP != 31 {
			return fmt.Errorf("rejected swing spent resources")
		}
		hp := near.HP
		if ok, msg, _, _ := w.tryAttack(player, near.ID, 0, now); !ok || msg != "ok" || near.HP >= hp || near.HP < hp-15 {
			return fmt.Errorf("hit ok=%v msg=%s hp %d -> %d", ok, msg, hp, near.HP)
		}
		if ok, msg, _, _ := w.tryAttack(player, near.ID, 0, now.Add(100*time.Millisecond)); ok || msg != "skill cooling" {
			return fmt.Errorf("cd ok=%v msg=%s", ok, msg)
		}
		if ok, msg, _, _ := w.tryAttack(player, near.ID, 0, now.Add(600*time.Millisecond)); !ok || msg != "ok" {
			return fmt.Errorf("cd ready ok=%v msg=%s", ok, msg)
		}
		return nil
	})
}

func TestAOESpendsMPOnce(t *testing.T) {
	w := newCombatWorld(t)
	content := loadTestContent(t)
	now := time.Unix(1_700_000_000, 0)
	callWorld(t, w, func(w *World) error {
		w.content = content
		player := &Entity{ID: 1, X: 32, Y: 32, Kind: "player", SpawnIdx: -1}
		initPlayer(player)
		grantLearned(player, 102, 1)
		inside := []*Entity{
			{ID: 2, Kind: "monster", TplID: 1, X: 33, Y: 32, HP: 100, MaxHP: 100, SpawnIdx: -1},
			{ID: 3, Kind: "monster", TplID: 1, X: 34, Y: 32, HP: 100, MaxHP: 100, SpawnIdx: -1},
		}
		outside := &Entity{ID: 4, Kind: "monster", TplID: 1, X: 35, Y: 32, HP: 100, MaxHP: 100, SpawnIdx: -1}
		w.entities[player.ID] = player
		w.grid.Add(player.ID, player.X, player.Y)
		for _, e := range append(inside, outside) {
			w.entities[e.ID] = e
			w.grid.Add(e.ID, e.X, e.Y)
		}
		if ok, msg, _, _ := w.tryAttack(player, inside[1].ID, 102, now); !ok || msg != "ok" {
			return fmt.Errorf("aoe ok=%v msg=%s", ok, msg)
		}
		if player.MP != 23 {
			return fmt.Errorf("mp %d, want 23", player.MP)
		}
		for _, e := range inside {
			if e.HP >= 100 {
				return fmt.Errorf("monster %d was not hit", e.ID)
			}
		}
		if outside.HP != 100 {
			return fmt.Errorf("outside hp %d", outside.HP)
		}
		if ok, msg, _, _ := w.tryAttack(player, inside[1].ID, 102, now.Add(time.Second)); ok || msg != "skill cooling" || player.MP != 23 {
			return fmt.Errorf("second aoe ok=%v msg=%s mp=%d", ok, msg, player.MP)
		}
		return nil
	})
}

func TestAOERadiusAndCenter(t *testing.T) {
	for _, tc := range []struct{ id, inside, outside int }{
		{102, 31, 35}, // caster at 32, primary at 34
		{202, 36, 33}, // primary at 35, not centered on caster
	} {
		w := newCombatWorld(t)
		content := loadTestContent(t)
		sk := content.Skills[tc.id]
		sk.AOERadius = 0
		if err := validSkill(&sk); err != nil || sk.AOERadius != sk.Range {
			t.Fatalf("legacy radius: %+v, %v", sk, err)
		}
		sk.AOERadius = 1
		content.Skills[tc.id] = sk
		callWorld(t, w, func(w *World) error {
			w.content = content
			caster := &Entity{ID: 1, X: 32, Y: 32, SpawnIdx: -1}
			initPlayer(caster)
			caster.Class, caster.Matk, caster.MP = sk.Classes[0], 20, 100
			grantLearned(caster, sk.ID, 1)
			w.entities[1] = caster
			w.grid.Add(1, 32, 32)
			for i, x := range []int{32 + sk.Range, tc.inside, tc.outside} {
				m := &Entity{ID: int64(i + 2), Kind: "monster", X: x, Y: 32, HP: 100, MaxHP: 100, SpawnIdx: -1}
				w.entities[m.ID] = m
				w.grid.Add(m.ID, x, 32)
			}
			if ok, msg, _, _ := w.tryAttack(caster, 2, sk.ID, time.Now()); !ok {
				return fmt.Errorf("skill %d rejected: %s", sk.ID, msg)
			}
			if w.entities[2].HP >= 100 || w.entities[3].HP >= 100 || w.entities[4].HP != 100 {
				return fmt.Errorf("skill %d primary/inside/outside HP: %d/%d/%d", sk.ID, w.entities[2].HP, w.entities[3].HP, w.entities[4].HP)
			}
			return nil
		})
	}
}

func TestAOESplashPlayers(t *testing.T) {
	for _, skillID := range []int{102, 202, 302} {
		for _, pk := range []bool{false, true} {
			t.Run(fmt.Sprintf("skill=%d/pk=%v", skillID, pk), func(t *testing.T) {
				w := newCombatWorld(t)
				content := loadTestContent(t)
				callWorld(t, w, func(w *World) error {
					w.content = content
					w.safe = nil
					skill := content.Skills[skillID]
					caster := &Entity{ID: 1, X: 32, Y: 32, SpawnIdx: -1}
					initPlayer(caster)
					caster.Class, caster.PKMode = skill.Classes[0], pk
					grantLearned(caster, skillID, 1)
					caster.MP, caster.Atk, caster.DmgMin, caster.Matk = 100, 10, 10, 10
					monster := &Entity{ID: 2, Kind: "monster", X: 33, Y: 32, HP: 100, MaxHP: 100, SpawnIdx: -1}
					primary := &Entity{ID: 3, Kind: "player", X: 32 + skill.Range, Y: 32 + skill.Range, HP: 100, MaxHP: 100}
					secondary := &Entity{ID: 4, Kind: "player", X: 31, Y: 32, HP: 100, MaxHP: 100}
					outside := &Entity{ID: 5, Kind: "player", X: 32 + skill.Range + 1, Y: 32, HP: 100, MaxHP: 100}
					if skill.Range > 2 {
						secondary.X = primary.X + skill.AOERadius
						outside.X = secondary.X + 1
					}
					npc := &Entity{ID: 6, Kind: "npc", X: 33, Y: 33, HP: 100, MaxHP: 100}
					invulnerable := &Entity{ID: 7, Kind: "monster", X: 33, Y: 33, HP: 100, MaxHP: 100, Invulnerable: true}
					dead := &Entity{ID: 8, Kind: "player", X: 33, Y: 33, HP: 100, MaxHP: 100, Dead: true}
					for _, e := range []*Entity{caster, monster, primary, secondary, outside, npc, invulnerable, dead} {
						w.entities[e.ID] = e
						w.grid.Add(e.ID, e.X, e.Y)
					}
					target := monster
					if pk {
						// A diagonal corner is exactly at Chebyshev range, not outside it.
						target = primary
					}
					if ok, msg, _, _ := w.tryAttack(caster, target.ID, skillID, time.Now()); !ok {
						return fmt.Errorf("aoe rejected: %s", msg)
					}
					for _, e := range []*Entity{monster, primary, secondary} {
						wantHit := e == monster || pk
						if (e.HP < 100) != wantHit {
							return fmt.Errorf("entity %d hp=%d, want hit=%v", e.ID, e.HP, wantHit)
						}
					}
					for _, e := range []*Entity{outside, npc, invulnerable, dead} {
						if e.HP != 100 {
							return fmt.Errorf("excluded entity %d hp=%d", e.ID, e.HP)
						}
					}
					if caster.HP != caster.MaxHP || caster.MP != 100-skill.MP {
						return fmt.Errorf("caster hp=%d/%d mp=%d", caster.HP, caster.MaxHP, caster.MP)
					}
					return nil
				})
			})
		}
	}
}

func TestAOESplashRespectsSafeZone(t *testing.T) {
	w := newCombatWorld(t)
	content := loadTestContent(t)
	callWorld(t, w, func(w *World) error {
		w.content = content
		w.safe = [][4]int{{34, 32, 34, 32}}
		caster := &Entity{ID: 1, X: 32, Y: 32, SpawnIdx: -1}
		initPlayer(caster)
		caster.PKMode = true
		grantLearned(caster, 102, 1)
		monster := &Entity{ID: 2, Kind: "monster", X: 33, Y: 32, HP: 100, MaxHP: 100, SpawnIdx: -1}
		protected := &Entity{ID: 3, Kind: "player", X: 34, Y: 32, HP: 100, MaxHP: 100}
		for _, e := range []*Entity{caster, monster, protected} {
			w.entities[e.ID] = e
			w.grid.Add(e.ID, e.X, e.Y)
		}
		if ok, msg, _, _ := w.tryAttack(caster, monster.ID, 102, time.Now()); !ok {
			return fmt.Errorf("aoe rejected: %s", msg)
		}
		if monster.HP >= 100 || protected.HP != 100 {
			return fmt.Errorf("monster hp=%d protected player hp=%d", monster.HP, protected.HP)
		}
		return nil
	})
}

func TestLevelUpAndRevive(t *testing.T) {
	w := newCombatWorld(t)
	callWorld(t, w, func(w *World) error {
		hero := &Entity{ID: 7, Name: "hero", Kind: "player", SpawnIdx: -1}
		initPlayer(hero)
		hero.HP = 40
		hero.MP = 5
		w.entities[hero.ID] = hero
		w.grantExp(hero, 2)
		if hero.Level != 2 || hero.Exp != 0 || hero.FreePoints != 5 || hero.MaxHP != 185 || hero.HP != 185 || hero.MaxMP != 31 || hero.MP != 31 || hero.Atk != 5 || hero.Def != 5 {
			return fmt.Errorf("level 2 hp=%d/%d mp=%d/%d atk=%d def=%d lv=%d exp=%d pts=%d", hero.HP, hero.MaxHP, hero.MP, hero.MaxMP, hero.Atk, hero.Def, hero.Level, hero.Exp, hero.FreePoints)
		}
		w.grantExp(hero, 7)
		if hero.Level != 3 || hero.Exp != 0 || hero.FreePoints != 10 || hero.MaxHP != 185 || hero.Atk != 5 || hero.Def != 5 || hero.HP != 185 {
			return fmt.Errorf("level 3 hp=%d/%d atk=%d def=%d lv=%d exp=%d pts=%d", hero.HP, hero.MaxHP, hero.Atk, hero.Def, hero.Level, hero.Exp, hero.FreePoints)
		}
		w.grantExp(hero, 5)
		if hero.Level != 3 || hero.Exp != 5 || hero.FreePoints != 10 || hero.MaxHP != 185 {
			return fmt.Errorf("partial exp lv=%d exp=%d maxhp=%d pts=%d", hero.Level, hero.Exp, hero.MaxHP, hero.FreePoints)
		}

		now := time.Unix(1_800_000_000, 0)
		hero.X, hero.Y = 40, 32
		hero.HP = 10
		w.grid.Add(hero.ID, hero.X, hero.Y)
		w.applyDamage(&Entity{ID: 8, Kind: "monster"}, hero, 0, 50, now, false)
		if !hero.Dead || hero.HP != 0 || w.inView(40, 32, hero.ID) {
			return fmt.Errorf("dead=%v hp=%d still in grid", hero.Dead, hero.HP)
		}
		w.tickRevive(now.Add(2 * time.Second))
		if !hero.Dead {
			return fmt.Errorf("revived early")
		}
		w.tickRevive(now.Add(3*time.Second - time.Millisecond))
		if !hero.Dead {
			return fmt.Errorf("revived before 3s")
		}
		w.tickRevive(now.Add(3 * time.Second))
		sx, sy := w.terrain.Spawn()
		if hero.Dead || hero.X != sx || hero.Y != sy || hero.HP != hero.MaxHP || hero.MP != hero.MaxMP || !w.inView(sx, sy, hero.ID) {
			return fmt.Errorf("revive dead=%v pos=%d,%d hp=%d/%d mp=%d/%d spawn %d,%d", hero.Dead, hero.X, hero.Y, hero.HP, hero.MaxHP, hero.MP, hero.MaxMP, sx, sy)
		}
		return nil
	})
}

func TestRegenSkipsNonPlayers(t *testing.T) {
	w := newCombatWorld(t)
	callWorld(t, w, func(w *World) error {
		player := &Entity{ID: 1, Kind: "player", HP: 50, MaxHP: 100, MP: 10, MaxMP: 50}
		monster := &Entity{ID: 2, Kind: "monster", HP: 10, MaxHP: 30}
		blank := &Entity{ID: 3, HP: 1, MaxHP: 10}
		dead := &Entity{ID: 4, Kind: "player", HP: 0, MaxHP: 100, MP: 0, MaxMP: 50, Dead: true}
		for _, e := range []*Entity{player, monster, blank, dead} {
			w.entities[e.ID] = e
		}
		w.tickRegen(1)
		if player.HP != 51 || player.MP != 12 || monster.HP != 10 || blank.HP != 1 || dead.HP != 0 {
			return fmt.Errorf("regen player=%d/%d monster=%d blank=%d dead=%d", player.HP, player.MP, monster.HP, blank.HP, dead.HP)
		}
		return nil
	})
}

func newCombatWorld(t *testing.T) *World {
	t.Helper()
	w := NewWorld("newbie", loadNewbie(t), nil, discardLog())
	// alwaysLow → hit connects, crit may proc; tests that need failures overwrite rnd.
	w.rnd = alwaysLow
	t.Cleanup(func() { w.Stop() })
	return w
}

func loadTestContent(t *testing.T) *Content {
	t.Helper()
	c, err := LoadContent(filepath.Join(moduleRoot(t), "configs"))
	if err != nil {
		t.Fatal(err)
	}
	return c
}

func callWorld(t *testing.T, w *World, fn func(*World) error) {
	t.Helper()
	errCh := make(chan error, 1)
	w.post(func(w *World) {
		errCh <- fn(w)
	})
	select {
	case err := <-errCh:
		if err != nil {
			t.Fatal(err)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("world call timed out")
	}
}
