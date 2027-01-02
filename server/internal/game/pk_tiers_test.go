package game

import (
	"fmt"
	"testing"
	"time"
)

func TestPKFieldTiers(t *testing.T) {
	callWorld(t, newLorenciaWorld(t), func(w *World) error {
		now := time.Now()
		a := socialPlayer(w, "outlaw", 1, classWarrior, 50, 30, 30)
		b := socialPlayer(w, "hunter", 2, classMage, 50, 31, 30)
		w.content.Wanted = wantedConfig{Step: 1000, Cap: 4500}
		a.Gold = 5000
		w.recompute(a, true)
		base := a.Atk
		for i, gold := range []int{0, 1000, 2000, 3000, 4500} {
			w.notePlayerKill(a, b, now)
			if a.wantedGold != gold || a.Gold+gold != 5000 || a.Atk != base*[]int{95, 90, 90, 90, 80}[i]/100 {
				return fmt.Errorf("tier %d attack %d/%d bounty %d", i+1, a.Atk, base, a.wantedGold)
			}
		}
		if pkRisk[pkLevel(a.PKCount)] != 80 {
			return fmt.Errorf("outlaw risk")
		}
		w.rnd = alwaysLow
		a.Inv[0] = Item{TplID: 101, Count: 1}
		w.instance = true
		w.murdererDrop(a, now)
		w.instance = false
		w.safe = [][4]int{{30, 30, 31, 31}}
		w.murdererDrop(a, now)
		if len(w.drops) != 0 {
			return fmt.Errorf("protected death dropped gear")
		}
		w.safe = nil
		before := b.Gold
		w.applyDamage(b, a, 0, 1000000, now, false)
		if !a.Dead || len(w.drops) != 1 || a.wantedGold != 0 || b.Gold != before+4500 {
			return fmt.Errorf("field settlement: dead=%v drops=%d gold=%d", a.Dead, len(w.drops), b.Gold)
		}
		for range 5 {
			w.tickPK(pkDecaySec)
		}
		if a.Atk != base {
			return fmt.Errorf("decay did not restore attack")
		}
		return nil
	})
}
