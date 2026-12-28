package game

import (
	"fmt"
	"math/rand/v2"
	"path/filepath"
	"slices"
	"testing"

	"mirserver/internal/net"
)

// PCG seeds are fixed; both branches must be observed, not probabilistic tests.
func TestUpgradeMissingLevels(t *testing.T) {
	w := newCombatWorld(t)
	callWorld(t, w, func(w *World) error {
		w.content = loadTestContent(t)
		h := gearHero(w)
		for target := 10; target <= 15; target++ {
			success, failure := false, false
			for seed := uint64(1); seed <= 32; seed++ {
				w.rnd = rand.New(rand.NewPCG(seed, 17))
				h.Gold = 1000000
				h.Inv[0] = Item{TplID: 3, Count: 1, Level: target - 1}
				h.Inv[1] = Item{TplID: tplSoul, Count: 2}
				r := w.tryEnhance(h, 0, 1)
				if !r.OK {
					return fmt.Errorf("+%d rejected: %+v", target, r)
				}
				if h.Inv[1].Count != 1 {
					return fmt.Errorf("jewel not spent")
				}
				if r.Success {
					success = true
					if r.Level != target {
						return fmt.Errorf("success level %d", r.Level)
					}
				} else {
					failure = true
					if r.Level != 0 {
						return fmt.Errorf("high enhancement failure should reset, got %d", r.Level)
					}
				}
			}
			if !success || !failure {
				return fmt.Errorf("+%d missing seeded branch", target)
			}
		}
		return nil
	})
}

func TestUpgradeAdditionAndSocket(t *testing.T) {
	w := newCombatWorld(t)
	callWorld(t, w, func(w *World) error {
		w.content = loadTestContent(t)
		h := gearHero(w)
		for _, jewel := range []int{204, 205} {
			success, failure := false, false
			for seed := uint64(1); seed <= 32; seed++ {
				w.rnd = rand.New(rand.NewPCG(seed, 17))
				h.Gold = 1000000
				h.Inv[0] = Item{TplID: 3, Count: 1, Level: 7}
				h.Inv[1] = Item{TplID: jewel, Count: 2}
				r := w.tryEnhance(h, 0, 1)
				if !r.OK {
					return fmt.Errorf("jewel %d rejected: %+v", jewel, r)
				}
				if h.Inv[0].Level != 7 || h.Inv[1].Count != 1 {
					return fmt.Errorf("unexpected level/material mutation")
				}
				if r.Success {
					success = true
					if len(h.Inv[0].Exc) != 1 {
						return fmt.Errorf("missing upgrade metadata")
					}
					restored := w.storedItem(3, 1, 7, h.Inv[0].Exc, false)
					if fmt.Sprint(restored.Exc) != fmt.Sprint(h.Inv[0].Exc) {
						return fmt.Errorf("upgrade lost in save load")
					}
					h.Equip["weapon"] = h.Inv[0]
					w.recompute(h, true)
					upgraded := h.Atk
					h.Equip["weapon"] = Item{TplID: 3, Count: 1, Level: 7}
					w.recompute(h, true)
					if upgraded <= h.Atk {
						return fmt.Errorf("upgrade has no combat effect")
					}
				} else {
					failure = true
					if len(h.Inv[0].Exc) != 0 {
						return fmt.Errorf("failure added metadata")
					}
				}
			}
			if !success || !failure {
				return fmt.Errorf("jewel %d missing seeded branch", jewel)
			}
		}
		return nil
	})
}

func TestUpgradeAdminValidationAndReload(t *testing.T) {
	r, path := adminFixture(t)
	dir := filepath.Dir(path)
	before := r.currentContent()
	rule := before.Upgrades[10]
	rule.Rate = 101
	if out := tableRequest(r, dir, "PUT", "upgrades", "", rule); out.Code != 400 {
		t.Fatalf("invalid rate accepted %d %s", out.Code, out.Body.String())
	}
	if r.currentContent() != before {
		t.Fatal("invalid edit published")
	}
	rule.Rate = 42
	out := tableRequest(r, dir, "PUT", "upgrades", "", rule)
	if out.Code != 200 {
		t.Fatalf("edit %d %s", out.Code, out.Body.String())
	}
	now := r.currentContent()
	if now.Upgrades[10].Rate != 42 || now.CatalogVersion() == before.CatalogVersion() {
		t.Fatal("rule/catalog not published")
	}
	disk, err := LoadContent(dir)
	if err != nil || disk.Upgrades[10].Rate != 42 {
		t.Fatalf("disk rule %v", err)
	}
	rule.Target = 9
	if out := tableRequest(r, dir, "PUT", "upgrades", "", rule); out.Code != 400 {
		t.Fatal("duplicate target accepted")
	}
}

func TestUpgradeRejectedAttemptsPreserveResources(t *testing.T) {
	w := newCombatWorld(t)
	callWorld(t, w, func(w *World) error {
		w.content = loadTestContent(t)
		h := gearHero(w)
		h.Inv[0] = Item{TplID: 3, Count: 1, Level: 9}
		h.Inv[1] = Item{TplID: 202, Count: 2}
		if r := w.tryEnhance(h, 0, 1); r.OK || r.Msg != msgNotEnoughGold || h.Inv[1].Count != 2 || h.Inv[0].Level != 9 {
			return fmt.Errorf("poor attempt mutated: %+v", r)
		}
		h.Gold = 1000000
		h.Inv[0].Level = 15
		if r := w.tryEnhance(h, 0, 1); r.OK || h.Gold != 1000000 || h.Inv[1].Count != 2 {
			return fmt.Errorf("cap attempt mutated: %+v", r)
		}
		for _, kind := range []string{"add", "socket"} {
			cap := 7
			jewel := 204
			if kind == "socket" {
				cap = 5
				jewel = 205
			}
			h.Inv[0] = Item{TplID: 3, Count: 1}
			h.Inv[1] = Item{TplID: jewel, Count: 99}
			w.rnd = rand.New(fixedSource(1 << 53))
			for target := 1; target <= cap; target++ {
				r := w.tryEnhance(h, 0, 1)
				if !r.OK || !r.Success || upgradeRank(h.Inv[0], kind) != target {
					return fmt.Errorf("%s target %d: %+v", kind, target, r)
				}
			}
			gold, count := h.Gold, h.Inv[1].Count
			if r := w.tryEnhance(h, 0, 1); r.OK || h.Gold != gold || h.Inv[1].Count != count {
				return fmt.Errorf("%s cap mutated", kind)
			}
		}
		return nil
	})
}

func TestUpgradeSeededLowLevels(t *testing.T) {
	w := newCombatWorld(t)
	callWorld(t, w, func(w *World) error {
		w.content = loadTestContent(t)
		h := gearHero(w)
		for target := 1; target <= 9; target++ {
			success, failure := false, false
			for seed := uint64(1); seed <= 32; seed++ {
				w.rnd = rand.New(rand.NewPCG(seed, 17))
				jewel := 201
				if target > 6 {
					jewel = 202
				}
				h.Inv[0] = Item{TplID: 3, Count: 1, Level: target - 1}
				h.Inv[1] = Item{TplID: jewel, Count: 2}
				r := w.tryEnhance(h, 0, 1)
				if !r.OK || h.Inv[1].Count != 1 {
					return fmt.Errorf("target %d: %+v", target, r)
				}
				if r.Success {
					success = true
					if r.Level != target {
						return fmt.Errorf("target %d success level %d", target, r.Level)
					}
				} else {
					failure = true
					if r.Level != max(6, target-2) {
						return fmt.Errorf("target %d failure level %d", target, r.Level)
					}
				}
			}
			if !success || target > 6 && !failure || target <= 6 && failure {
				return fmt.Errorf("target %d seeded branches %v/%v", target, success, failure)
			}
		}
		return nil
	})
}

func TestUnsocketClearsLastOrSpecific(t *testing.T) {
	w := newCombatWorld(t)
	callWorld(t, w, func(w *World) error {
		w.content = loadTestContent(t)
		h := gearHero(w)
		h.Gold = 1000000
		h.Inv[0] = Item{TplID: 3, Count: 1, Level: 7, Exc: []string{"socket:1", "socket:2", "add:1"}}
		h.Inv[1] = Item{TplID: tplSeed, Count: 5}
		r := w.tryUnsocket(h, 0, 1, 0)
		if !r.OK || !r.Success || r.Socket != 2 || r.Msg != msgOK {
			return fmt.Errorf("last socket: %+v", r)
		}
		if fmt.Sprint(h.Inv[0].Exc) != "[socket:1 add:1]" || h.Inv[1].Count != 4 || h.Gold != 980000 {
			return fmt.Errorf("last socket mutation exc=%v jewel=%d gold=%d", h.Inv[0].Exc, h.Inv[1].Count, h.Gold)
		}
		r = w.tryUnsocket(h, 0, 1, 1)
		if !r.OK || !r.Success || r.Socket != 1 {
			return fmt.Errorf("specific socket: %+v", r)
		}
		if fmt.Sprint(h.Inv[0].Exc) != "[add:1]" || upgradeRank(h.Inv[0], "socket") != 0 {
			return fmt.Errorf("specific left %v", h.Inv[0].Exc)
		}
		return nil
	})
}

func TestUnsocketRejectsPreserveResources(t *testing.T) {
	w := newCombatWorld(t)
	callWorld(t, w, func(w *World) error {
		w.content = loadTestContent(t)
		h := gearHero(w)
		h.Gold = 1000000
		h.Inv[0] = Item{TplID: 3, Count: 1, Level: 7}
		h.Inv[1] = Item{TplID: tplSeed, Count: 2}
		if r := w.tryUnsocket(h, 0, 1, 0); r.OK || r.Msg != msgNoSocket || h.Gold != 1000000 || h.Inv[1].Count != 2 {
			return fmt.Errorf("empty sockets: %+v", r)
		}
		h.Inv[0].Exc = []string{"socket:1", "socket:3"}
		if r := w.tryUnsocket(h, 0, 1, 2); r.OK || r.Msg != msgNoSocket || h.Gold != 1000000 {
			return fmt.Errorf("missing hole: %+v", r)
		}
		h.Inv[2] = Item{TplID: 403, Count: 1, Level: 0, Exc: []string{"socket:1"}}
		if r := w.tryUnsocket(h, 2, 1, 1); r.OK || r.Msg != msgNotEquip || h.Inv[1].Count != 2 {
			return fmt.Errorf("wings: %+v", r)
		}
		h.Gold = 1000
		if r := w.tryUnsocket(h, 0, 1, 1); r.OK || r.Msg != msgNotEnoughGold || h.Inv[1].Count != 2 {
			return fmt.Errorf("poor: %+v", r)
		}
		h.Gold = 1000000
		h.Inv[1] = Item{TplID: tplBless, Count: 2}
		if r := w.tryUnsocket(h, 0, 1, 1); r.OK || r.Msg != msgNotJewel || h.Gold != 1000000 {
			return fmt.Errorf("wrong jewel: %+v", r)
		}
		h.Inv[1] = Item{TplID: tplSeed, Count: 2}
		if r := w.tryUnsocket(h, 0, 0, 1); r.OK || r.Msg != msgBadSlot {
			return fmt.Errorf("same slot: %+v", r)
		}
		if r := w.tryUnsocket(h, 0, 1, 6); r.OK || r.Msg != msgBadSlot {
			return fmt.Errorf("bad socket: %+v", r)
		}
		return nil
	})
}

func TestUnsocketSeededFailureKeepsSocket(t *testing.T) {
	w := newCombatWorld(t)
	callWorld(t, w, func(w *World) error {
		w.content = loadTestContent(t)
		for id, r := range w.content.Upgrades {
			if r.Kind == "unsocket" {
				r.Rate = 50
				w.content.Upgrades[id] = r
			}
		}
		h := gearHero(w)
		success, failure := false, false
		for seed := uint64(1); seed <= 32; seed++ {
			w.rnd = rand.New(rand.NewPCG(seed, 17))
			h.Gold = 1000000
			h.Inv[0] = Item{TplID: 3, Count: 1, Level: 7, Exc: []string{"socket:1", "socket:2"}}
			h.Inv[1] = Item{TplID: tplSeed, Count: 2}
			r := w.tryUnsocket(h, 0, 1, 0)
			if !r.OK || r.Socket != 2 || h.Inv[1].Count != 1 || h.Gold != 980000 {
				return fmt.Errorf("seed %d: %+v jewel=%d gold=%d", seed, r, h.Inv[1].Count, h.Gold)
			}
			if r.Success {
				success = true
				if slices.Contains(h.Inv[0].Exc, "socket:2") || !slices.Contains(h.Inv[0].Exc, "socket:1") {
					return fmt.Errorf("seed %d success left %v", seed, h.Inv[0].Exc)
				}
			} else {
				failure = true
				if fmt.Sprint(h.Inv[0].Exc) != "[socket:1 socket:2]" {
					return fmt.Errorf("seed %d failure mutated %v", seed, h.Inv[0].Exc)
				}
			}
		}
		if !success || !failure {
			return fmt.Errorf("missing seeded branch success=%v failure=%v", success, failure)
		}
		return nil
	})
}

func TestUnsocketSavesOnAcceptedAttempt(t *testing.T) {
	db := newCountingPlayers()
	w := newCombatWorld(t)
	w.UseStore(db)
	callWorld(t, w, func(w *World) error {
		w.content = loadTestContent(t)
		sess := &net.Session{}
		h := gearHero(w)
		h.AccountID = 77
		bindPlayer(w, h, sess)
		h.Gold = 1000000
		h.Inv[0] = Item{TplID: 3, Count: 1, Level: 7, Exc: []string{"socket:1"}}
		h.Inv[1] = Item{TplID: tplSeed, Count: 2}
		before := db.saves()
		w.handleUnsocket(sess, 1, 0, 1, 1)
		if db.saves() != before+1 {
			return fmt.Errorf("success save %d→%d", before, db.saves())
		}
		if slices.Contains(h.Inv[0].Exc, "socket:1") {
			return fmt.Errorf("socket not cleared: %v", h.Inv[0].Exc)
		}
		before = db.saves()
		w.handleUnsocket(sess, 2, 0, 1, 1)
		if db.saves() != before {
			return fmt.Errorf("rejected attempt should not save")
		}
		return nil
	})
}
