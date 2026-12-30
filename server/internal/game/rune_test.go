package game

import (
	"fmt"
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestRuneCombatAndSet(t *testing.T) {
	w := newCombatWorld(t)
	c := loadTestContent(t)
	callWorld(t, w, func(w *World) error {
		w.content = c
		w.rnd = alwaysLow
		e := &Entity{ID: 1, X: 32, Y: 32}
		initPlayer(e)
		grantLearned(e, 101, 1)
		e.Atk, e.DmgMin = 100, 100
		e.RuneMasks = map[int]int{101: fullSet}
		mob := &Entity{ID: 2, Kind: "monster", TplID: 1, X: 33, Y: 32, HP: 2000, MaxHP: 2000, SpawnIdx: -1}
		for _, p := range []*Entity{e, mob} {
			w.entities[p.ID] = p
			w.grid.Add(p.ID, p.X, p.Y)
		}
		now := time.Now()
		e.MP = 8
		if ok, msg, crit, miss := w.tryAttack(e, 2, 101, now); !ok || !crit || miss || e.MP != 0 || mob.HP != 1760 {
			return fmt.Errorf("full set: %s crit=%v miss=%v mp=%d hp=%d", msg, crit, miss, e.MP, mob.HP)
		}
		for _, s := range skillSyncOf(w, e).Skills {
			if s.SkillID == 101 && (s.MP != 8 || s.CDMs != 7200 || s.CooldownMs > 7200) {
				return fmt.Errorf("sync %+v", s)
			}
		}
		e.MP = 8
		if ok, msg, _, _ := w.tryAttack(e, 2, 101, now.Add(7199*time.Millisecond)); ok || msg != msgSkillCooling || e.MP != 8 {
			return fmt.Errorf("early cast: %s", msg)
		}
		e.RuneMasks[101] &^= critSocket
		if ok, msg, crit, _ := w.tryAttack(e, 2, 101, now.Add(7200*time.Millisecond)); !ok || crit || mob.HP != 1536 {
			return fmt.Errorf("partial set: %s crit=%v hp=%d", msg, crit, mob.HP)
		}
		if s := c.Rune.apply(e, c.Skills[102]); s.Mult != 1.2 || s.MP != 8 || s.CDMs != 5000 || c.Skills[101].Mult != 2 {
			return fmt.Errorf("runes leaked across skills or changed template")
		}
		return nil
	})
}

func TestRuneEquipRulesAndSave(t *testing.T) {
	w, e := salvageFixture(t)
	initPlayer(e)
	grantLearned(e, 101, 1)
	grantLearned(e, 201, 1)
	ask := func(action string, id int, kind string) bool {
		return w.tryRune(e, proto.RuneReq{Action: action, Skill: id, Kind: kind}).OK
	}
	if ask("equip", 101, "damage") || ask("buy", 0, "damage") {
		t.Fatal("empty stock or balance accepted")
	}
	e.Inv[0] = Item{TplID: essenceID, Count: 99}
	e.Inv[47] = Item{TplID: essenceID, Count: 25}
	if !ask("buy", 0, "damage") || e.Inv[47].Count != 4 || e.RuneStock[0] != 1 {
		t.Fatal("split stack exchange")
	}
	for _, id := range []int{0, 1, 102, 201, 999} {
		if ask("equip", id, "damage") {
			t.Fatalf("invalid skill %d", id)
		}
	}
	e.Dead = true
	if ask("equip", 101, "damage") {
		t.Fatal("dead")
	}
	e.Dead = false
	if ask("equip", 101, "fake") || !ask("equip", 101, "damage") {
		t.Fatal("kind validation")
	}
	w.rnd = alwaysLow
	w.dropRune(e)
	if e.RuneStock[0] != 1 || ask("equip", 101, "damage") {
		t.Fatal("drop or duplicate")
	}
	saved := w.snapshotPlayer(e)
	w.players = failingBagStore{store.NewMemory()}
	if ask("unequip", 101, "damage") || e.RuneMasks[101] != damageSocket || e.RuneStock[0] != 1 {
		t.Fatal("failed save mutated live state")
	}
	w.players = store.NewMemory()
	if !ask("unequip", 101, "damage") || ask("unequip", 101, "damage") || e.RuneStock[0] != 2 {
		t.Fatal("unequip must refund exactly once")
	}
	w.applyPlayerData(e, saved)
	if e.RuneMasks[101] != damageSocket || e.RuneStock[0] != 1 {
		t.Fatal("snapshot roundtrip")
	}
}
