package game

import (
	"mirserver/internal/store"
	"reflect"
	"sync/atomic"
	"testing"
	"time"
)

func TestCraftCostsAndQuality(t *testing.T) {
	w := newWorld("lorencia", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	r := &w.content.Craft
	now := time.Now()
	for i := range r.Recipes {
		v := &r.Recipes[i]
		for level := 1; level <= 10; level++ {
			s, c := v.odds(level)
			if s < 1 || s > 100 || c < 0 || c > 100 {
				t.Fatal("odds", s, c)
			}
		}
		for _, quality := range []string{"fail", "normal", "critical"} {
			e := &Entity{Kind: "player"}
			a := &e.ach
			a.CraftXP = (v.Level - 1) * r.Levelup
			a.Garden.Herbs = v.Herbs
			if v.Ore > 0 {
				a.Mining.Stock[v.Ore-1] = v.Ores
			}
			if v.Fish > 0 {
				a.Fishing.Stock[v.Fish-1] = v.FishQty
			}
			v.Success, v.Crit = 100, 0
			factor := 1
			if quality == "fail" {
				v.Success = 0
			}
			if quality == "critical" {
				v.Crit = 100
				factor = 2
			}
			got, msg := w.craft(e, v.ID, now)
			if got != quality || a.Garden.Herbs != 0 || a.Mining.Stock != [4]int{} || a.Fishing.Stock != [4]int{} || a.CraftXP != (v.Level-1)*r.Levelup+1 {
				t.Fatal(v, got, msg)
			}
			switch {
			case quality == "fail":
				if e.Inv[0].Count != 0 || a.Garden.FoodUntil != 0 {
					t.Fatal("failed craft rewarded")
				}
			case v.Item == 0:
				if a.Garden.FoodUntil-now.Unix() != int64(factor*v.Count*w.content.Farm.Seconds) {
					t.Fatal("buff duration")
				}
			case w.content.Items[v.Item].Type == "equip":
				if bagCount(e, v.Item) != factor {
					t.Fatal("wrong gear yield", msg)
				}
				for _, it := range e.Inv[:factor] {
					if it.TplID != v.Item || it.Count != 1 || len(it.Exc) != factor || factor == 2 && it.Exc[0] == it.Exc[1] {
						t.Fatal(it)
					}
					for _, code := range it.Exc {
						if !validExc(w.content.Items[v.Item], code) {
							t.Fatal(code)
						}
					}
				}
			default:
				if bagCount(e, v.Item) != factor*v.Count {
					t.Fatal("wrong yield")
				}
			}
		}
	}
}
func TestCraftAtomicUnlock(t *testing.T) {
	w := newWorld("lorencia", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	r := &w.content.Craft
	e := &Entity{Kind: "player", AccountID: 1}
	a := &e.ach
	a.CraftXP = r.Levelup - 1
	a.Garden.Herbs = 6
	a.Fishing.Stock = [4]int{1, 1}
	reject := func(id int) {
		t.Helper()
		before := *e
		if q, msg := w.craft(e, id, time.Now()); q != "" || msg == "" || !reflect.DeepEqual(*e, before) {
			t.Fatal("not atomic", id, q, msg)
		}
	}
	reject(0)
	reject(3)
	a.Fishing.Stock[0] = 0
	reject(2)
	a.Fishing.Stock[0] = 1
	for i := range e.Inv {
		e.Inv[i] = Item{TplID: 101, Count: stackMax}
	}
	reject(2)
	e.Inv[0] = Item{}
	w.players = failingBagStore{store.NewMemory()}
	reject(2)
	w.players = nil
	if q, _ := w.craft(e, 2, time.Now()); q == "" || r.level(a.CraftXP) != 2 {
		t.Fatal("level up")
	}
	a.Garden.FoodUntil = time.Now().Unix() + 600
	reject(3)
	a.Garden.FoodUntil = 0
	if q, _ := w.craft(e, 3, time.Now()); q == "" || r.level(100000) != 10 {
		t.Fatal("unlock or level cap")
	}
}
