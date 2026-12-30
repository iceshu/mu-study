package game

import (
	"fmt"
	"math/rand/v2"
	"testing"
)

// Replay a particular percentile on every attempt, independent of earlier rolls.
func pityRoll(w *World, percentile int) {
	for seed := uint64(1); ; seed++ {
		if rand.New(rand.NewPCG(seed, 17)).IntN(100) == percentile {
			w.rnd = rand.New(rand.NewPCG(seed, 17))
			return
		}
	}
}

func TestPityAccumulationGuaranteeReset(t *testing.T) {
	w := newCombatWorld(t)
	callWorld(t, w, func(w *World) error {
		w.content = loadTestContent(t)
		h := gearHero(w)
		h.Inv[0] = Item{TplID: 3, Count: 1, Level: 6}
		h.Inv[1] = Item{TplID: tplSoul, Count: 10}
		h.Inv[2] = h.Inv[0]
		p := w.content.Pity
		if p == nil {
			return fmt.Errorf("missing pity rules")
		}
		for n := 1; n <= p.Cap; n++ {
			pityRoll(w, 99)
			r := w.tryEnhance(h, 0, 1)
			if !r.OK || r.Success || h.Inv[0].Pity != n || h.Inv[2].Pity != 0 {
				return fmt.Errorf("failure %d: %+v bag %+v", n, r, h.Inv[:3])
			}
		}
		saved := w.snapshotPlayer(h)
		h.Inv[0] = Item{}
		w.applyPlayerData(h, saved)
		sync := w.inventorySyncOf(h)
		if sync.PityRules != p || sync.Slots[0].Pity != p.Cap {
			return fmt.Errorf("lost pity on reload")
		}
		pityRoll(w, 99)
		r := w.tryEnhance(h, 0, 1)
		if !r.Success || r.Level != 7 || h.Inv[0].Pity != 0 || h.Inv[1].Count != 9-p.Cap {
			return fmt.Errorf("guarantee: %+v bag %+v", r, h.Inv[:3])
		}
		return nil
	})
}

func TestPityBoostAndCharm(t *testing.T) {
	w := newCombatWorld(t)
	callWorld(t, w, func(w *World) error {
		w.content = loadTestContent(t)
		h := gearHero(w)
		h.Inv[0] = Item{TplID: 3, Count: 1, Level: 6}
		h.Inv[1] = Item{TplID: tplSoul, Count: 5}
		pityRoll(w, 55)
		if r := w.tryEnhance(h, 0, 1); !r.OK || r.Success {
			return fmt.Errorf("expected base failure: %+v", r)
		}
		if r := w.tryEnhance(h, 0, 1, true); r.OK || h.Inv[1].Count != 4 || h.Inv[0].Pity != 1 {
			return fmt.Errorf("missing charm not atomic: %+v", r)
		}
		pityRoll(w, 55)
		if r := w.tryEnhance(h, 0, 1); !r.Success || h.Inv[0].Pity != 0 {
			return fmt.Errorf("expected boosted success: %+v", r)
		}
		p := w.content.Pity
		if !w.addItem(h, Item{TplID: p.Charm, Count: 2}) || h.Inv[2].Count != 2 {
			return fmt.Errorf("charm must stack")
		}
		pityRoll(w, 64)
		if r := w.tryEnhance(h, 0, 1, true); !r.Success || h.Inv[2].Count != 1 {
			return fmt.Errorf("charm boost: %+v", r)
		}
		h.Inv[0].Pity = p.Cap
		if r := w.tryEnhance(h, 0, 1, true); r.OK || h.Inv[2].Count != 1 || h.Inv[1].Count != 2 {
			return fmt.Errorf("wasted charm at cap: %+v", r)
		}
		h.Gold = 10000
		h.Inv[3] = Item{TplID: tplLife, Count: 2}
		if r := w.tryEnhance(h, 0, 3, true); r.OK || h.Gold != 10000 || h.Inv[3].Count != 2 {
			return fmt.Errorf("charm accepted for addition: %+v", r)
		}
		if r := w.tryEnhance(h, 0, 3); !r.OK || h.Inv[0].Pity != p.Cap {
			return fmt.Errorf("addition affected pity: %+v", r)
		}
		return nil
	})
}
