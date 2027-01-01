package game

import (
	"fmt"
	"testing"
	"time"
)

func TestComboWindowAndReset(t *testing.T) {
	r := loadTestContent(t).Combo
	e := &Entity{Kind: "player"}
	now := time.Unix(100, 0)
	for i, ms := range []int{0, 3000, 3000, 5999, 9000} {
		got := r.hit(e, now.Add(time.Duration(ms)*time.Millisecond))
		if got == nil || got.Hits != []int{1, 2, 2, 3, 1}[i] || got.WindowMS != 3000 {
			t.Fatalf("at %dms: %+v", ms, got)
		}
	}
	clearCombatStatus(e)
	if got := r.hit(e, now.Add(10*time.Second)); got.Hits != 1 || got.Best != 3 || !e.dirty {
		t.Fatalf("after death: %+v", got)
	}
}

func TestComboPreviewUsesConfiguredTiers(t *testing.T) {
	r := ComboRules{WindowMS: 2000, Tiers: []struct{ Hits, Bonus int }{{2, 8}, {4, 17}}}
	e := &Entity{Kind: "player"}
	for i, want := range [][3]int{{0, 2, 8}, {8, 4, 17}, {8, 4, 17}, {17, 0, 0}} {
		got := r.hit(e, time.Unix(100+int64(i), 0))
		if [3]int{got.Bonus, got.NextHits, got.NextBonus} != want {
			t.Fatalf("hit %d: %+v want %v", i+1, got, want)
		}
	}
}

func TestComboTierDamageAndSave(t *testing.T) {
	w := newCombatWorld(t)
	content := loadTestContent(t)
	callWorld(t, w, func(w *World) error {
		w.content = content
		p := &Entity{ID: 1}
		initPlayer(p)
		mob := &Entity{ID: 2, Kind: "monster", HP: 5000, MaxHP: 5000}
		now := time.Unix(100, 0)
		mob.Invulnerable = true
		w.resolveDamage(p, mob, 1, 100, now, false, false, true)
		mob.Invulnerable = false
		w.applyDamage(p, mob, 1, 100, now, false) // poison tick
		if p.combo.hits != 0 || mob.HP != 4900 {
			return fmt.Errorf("indirect/blocked damage advanced combo")
		}
		for i, want := range []int{100, 100, 105, 105, 110, 110, 110, 110, 110, 120, 120} {
			hp := mob.HP
			now = now.Add(time.Second)
			w.resolveDamage(p, mob, i%2, 100, now, false, false, true)
			if hp-mob.HP != want {
				return fmt.Errorf("hit %d: damage %d want %d", i+1, hp-mob.HP, want)
			}
		}
		restored := &Entity{}
		w.applyPlayerData(restored, w.snapshotPlayer(p))
		if restored.comboBest != 11 || restored.combo.hits != 0 {
			return fmt.Errorf("restored best=%d hits=%d", restored.comboBest, restored.combo.hits)
		}
		return nil
	})
}
