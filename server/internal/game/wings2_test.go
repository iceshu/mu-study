package game

import (
	"fmt"
	"math/rand/v2"
	"path/filepath"
	"testing"
)

func TestLoadWings2RecipeAndClass(t *testing.T) {
	c, err := LoadContent(filepath.Join(moduleRoot(t), "configs"))
	if err != nil {
		t.Fatal(err)
	}
	r, ok := c.Recipes[301]
	if !ok || r.Kind != "wings2" || r.Jewel != tplChaos || r.Rate != 40 || r.Gold != 100000 {
		t.Fatalf("recipe 301 %+v", r)
	}
	if r.FailConsumeJewel != true || r.FailConsumeExcellent != true || r.FailConsumeWing != false || r.FailConsumeGold != true {
		t.Fatalf("fail consume flags %+v", r)
	}
	want := map[int][2]int{1: {403, 413}, 2: {402, 412}, 3: {401, 411}, 4: {403, 413}, 5: {402, 412}, 6: {401, 411}}
	for id, pair := range want {
		cl := c.Classes[id]
		if cl.Wings != pair[0] || cl.Wings2 != pair[1] {
			t.Fatalf("class %d wings=%d/%d want %d/%d", id, cl.Wings, cl.Wings2, pair[0], pair[1])
		}
		it := c.Items[cl.Wings2]
		if it.Slot != "wings" || it.Def != 18 || it.DmgUp != 25 || it.Absorb != 25 {
			t.Fatalf("wings2 tpl %d %+v", cl.Wings2, it)
		}
	}
}

func TestChaosWings2SuccessAndFailure(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		w.content = loadTestContent(t)
		npc, _, ok := w.findNPC(5)
		if !ok {
			return fmt.Errorf("chaos goblin missing")
		}
		h := gearHero(w)
		h.X, h.Y = npc.X, npc.Y-1
		setup := func() {
			h.Inv = [bagSize]Item{}
			h.Inv[0] = Item{TplID: 403, Count: 1}                        // gen-1 wings
			h.Inv[1] = Item{TplID: 3, Count: 1, Exc: []string{"atkPct"}} // excellent
			h.Inv[2] = Item{TplID: tplChaos, Count: 2}
			h.Gold = 100000
		}

		setup()
		h.Inv[1].Exc = nil
		if res := w.tryChaos(h, 5, []int{0, 1, 2}); res.OK || res.Msg != msgBadMaterial {
			return fmt.Errorf("non-excellent: %+v", res)
		}
		setup()
		h.Gold = 99999
		if res := w.tryChaos(h, 5, []int{0, 1, 2}); res.OK || res.Msg != msgNotEnoughGold {
			return fmt.Errorf("short gold: %+v", res)
		}

		setup()
		w.rnd = alwaysHigh // fail (roll >= 40)
		res := w.tryChaos(h, 5, []int{0, 1, 2})
		if !res.OK || res.Success || res.Rate != 40 {
			return fmt.Errorf("fail result %+v", res)
		}
		if h.Gold != 0 || h.Inv[0].TplID != 403 || !slotEmpty(h.Inv[1]) || h.Inv[2].Count != 1 {
			return fmt.Errorf("fail consume gold=%d wing=%d exc=%v jewel=%d", h.Gold, h.Inv[0].TplID, h.Inv[1], h.Inv[2].Count)
		}
		if bagCount(h, 413) != 0 {
			return fmt.Errorf("fail should not craft wings2")
		}

		setup()
		w.rnd = alwaysLow // success (roll 0 < 40)
		res = w.tryChaos(h, 5, []int{0, 1, 2})
		if !res.OK || !res.Success || res.ResultTplID != 413 || res.Rate != 40 {
			return fmt.Errorf("success %+v", res)
		}
		if h.Gold != 0 || bagCount(h, 403) != 0 || bagCount(h, 3) != 0 || bagCount(h, tplChaos) != 1 || bagCount(h, 413) != 1 {
			return fmt.Errorf("success bag gold=%d w1=%d exc=%d jewel=%d w2=%d", h.Gold, bagCount(h, 403), bagCount(h, 3), bagCount(h, tplChaos), bagCount(h, 413))
		}
		return nil
	})
}

// Second-gen wings must inherit Luck from the lucky gen-1 wing; the wing
// cell is consumed, so the flag has to be captured before it is freed.
func TestLuckPreservedByChaosWings2(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		w.content = loadTestContent(t)
		npc, _, ok := w.findNPC(5)
		if !ok {
			return fmt.Errorf("chaos goblin missing")
		}
		h := gearHero(w)
		h.X, h.Y = npc.X, npc.Y-1
		h.Inv = [bagSize]Item{}
		h.Inv[0] = Item{TplID: 403, Count: 1, Luck: true} // lucky gen-1 wings
		h.Inv[1] = Item{TplID: 3, Count: 1, Exc: []string{"atkPct"}}
		h.Inv[2] = Item{TplID: tplChaos, Count: 2}
		h.Gold = 100000
		w.rnd = alwaysLow // success (roll 0 < 40)
		res := w.tryChaos(h, 5, []int{0, 1, 2})
		if !res.OK || !res.Success || res.ResultTplID != 413 {
			return fmt.Errorf("wings2 %+v", res)
		}
		for _, s := range h.Inv {
			if s.TplID == 413 {
				if !s.Luck {
					return fmt.Errorf("wings2 lost gen-1 wing luck: %+v", s)
				}
				return nil
			}
		}
		return fmt.Errorf("wings2 not in bag")
	})
}

func TestChaosWings2RateBoundary(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		w.content = loadTestContent(t)
		npc, _, ok := w.findNPC(5)
		if !ok {
			return fmt.Errorf("chaos goblin missing")
		}
		h := gearHero(w)
		h.X, h.Y = npc.X, npc.Y-1
		success, failure := false, false
		for seed := uint64(1); seed <= 64; seed++ {
			w.rnd = rand.New(rand.NewPCG(seed, 17))
			h.Inv = [bagSize]Item{}
			h.Inv[0] = Item{TplID: 403, Count: 1}
			h.Inv[1] = Item{TplID: 3, Count: 1, Exc: []string{"excDmg"}}
			h.Inv[2] = Item{TplID: tplChaos, Count: 1}
			h.Gold = 100000
			res := w.tryChaos(h, 5, []int{0, 1, 2})
			if !res.OK || res.Rate != 40 {
				return fmt.Errorf("seed %d %+v", seed, res)
			}
			if res.Success {
				success = true
				if bagCount(h, 413) != 1 {
					return fmt.Errorf("seed %d missing wings2", seed)
				}
			} else {
				failure = true
				if h.Inv[0].TplID != 403 {
					return fmt.Errorf("seed %d ate wing on fail", seed)
				}
			}
		}
		if !success || !failure {
			return fmt.Errorf("rate 40 missing branch success=%v failure=%v", success, failure)
		}
		return nil
	})
}

func TestChaosWings2PreservesGen1Recipe(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		w.content = loadTestContent(t)
		npc, _, ok := w.findNPC(5)
		if !ok {
			return fmt.Errorf("chaos goblin missing")
		}
		h := gearHero(w)
		h.X, h.Y = npc.X, npc.Y-1
		h.Inv[0] = Item{TplID: tplChaos, Count: 1}
		h.Inv[1] = Item{TplID: 3, Count: 1, Level: 4}
		h.Inv[2] = Item{TplID: tplBless, Count: 2}
		h.Gold = chaosGold
		w.rnd = alwaysLow
		res := w.tryChaos(h, 5, []int{0, 1, 2})
		if !res.OK || !res.Success || res.ResultTplID != 403 || bagCount(h, 403) != 1 {
			return fmt.Errorf("gen1 wing recipe broken %+v", res)
		}
		return nil
	})
}
