package game

import (
	"math/rand/v2"
	"reflect"
	"slices"
	"testing"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestReforgeRelogAndConfirm(t *testing.T) {
	w, e, _, _, _ := marketFixture(t)
	w.players = w.realm.marketDB
	e.Kind = "player"
	e.Gold = 50000
	e.Inv[0] = Item{TplID: 2, Count: 1, Level: 10, Luck: true, Exc: []string{"atkPct", "add:1", "mpKill", "socket:1", "gem:8101"}}
	e.Inv[1] = Item{TplID: 202, Count: 4}
	v := w.inventorySyncOf(e).Slots[0].Reforge
	q := proto.ReforgeReq{Slot: 0, ItemID: 2, Action: "preview", Lock: "atkPct", Token: v.Token}
	if res := w.tryReforge(e, q); !res.OK {
		t.Fatal(res)
	}
	if e.Gold != 20000 || !slotEmpty(e.Inv[1]) || e.Inv[0].Exc[2] != "mpKill" {
		t.Fatal(e.Gold, e.Inv[:2])
	}
	loaded := &Entity{Kind: "player", AccountID: e.AccountID}
	if ok, err := w.loadPlayerInto(loaded); !ok || err != nil {
		t.Fatal(ok, err)
	}
	v = w.inventorySyncOf(loaded).Slots[0].Reforge
	if v.Lock != "atkPct" || len(v.Pending) != 2 || !slices.Contains(v.Pending, v.Lock) || slices.Contains(v.Pending, "mpKill") || v.Pending[0] == v.Pending[1] {
		t.Fatal(v)
	}
	q.Token = v.Token
	if w.tryReforge(loaded, q).OK {
		t.Fatal("overwrote preview")
	}
	q.Action = "confirm"
	if res := w.tryReforge(loaded, q); !res.OK {
		t.Fatal(res)
	}
	it := loaded.Inv[0]
	if loaded.Gold != 20000 || !it.Luck || !slices.Equal(it.Exc, []string{v.Pending[0], "add:1", v.Pending[1], "socket:1", "gem:8101"}) || len(it.Reforge.Pending) != 0 || w.tryReforge(loaded, q).OK {
		t.Fatal(it)
	}
}

func TestReforgeAtomicKeep(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	e := &Entity{Kind: "player", AccountID: 1, Gold: 3999}
	e.Inv[0] = Item{TplID: 14, Count: 1, Exc: []string{"hpPct", "reflect"}}
	e.Inv[1] = Item{TplID: 201, Count: 2}
	q := proto.ReforgeReq{ItemID: 14, Action: "preview", Lock: "hpPct", Token: w.reforgeView(e.Inv[0]).Token}
	reject := func() {
		t.Helper()
		before := *e
		if w.tryReforge(e, q).OK || !reflect.DeepEqual(*e, before) {
			t.Fatal("non-atomic", q)
		}
	}
	reject()
	e.Gold = 4000
	e.Inv[1].Count = 1
	reject()
	e.Inv[1].Count = 2
	q.Lock = "bogus"
	reject()
	q.Lock = "hpPct"
	w.players = failingBagStore{store.NewMemory()}
	reject()
	w.players = nil
	if res := w.tryReforge(e, q); !res.OK {
		t.Fatal(res)
	}
	q.Action = "keep"
	reject()
	q.Token = w.reforgeView(e.Inv[0]).Token
	if res := w.tryReforge(e, q); !res.OK || e.Gold != 0 || !slotEmpty(e.Inv[1]) || !slices.Equal(e.Inv[0].Exc, []string{"hpPct", "reflect"}) || len(e.Inv[0].Reforge.Pending) > 0 {
		t.Fatal(res, e.Inv[:2])
	}
}

func TestReforgePowerAndEquipment(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	e := &Entity{Kind: "player", Class: 1, Level: 17, Str: 68, Agi: 32, Vit: 40, Ene: 21}
	e.Inv[0] = Item{TplID: 2, Count: 1, Exc: []string{"hpKill"}, Reforge: &store.ReforgeState{Pending: []string{"excDmg"}}}
	w.recompute(e, true)
	base := w.combatPower(e)
	before := w.inventorySyncOf(e).Slots[0]
	if ok, msg, _ := w.tryEquip(e, 0); !ok {
		t.Fatal(msg)
	}
	if ok, msg := w.tryUnequip(e, "weapon"); !ok {
		t.Fatal(msg)
	}
	q := proto.ReforgeReq{Action: "confirm", ItemID: 2, Token: before.Reforge.Token}
	if res := w.tryReforge(e, q); !res.OK {
		t.Fatal(res)
	}
	after := w.inventorySyncOf(e).Slots[0]
	if *after.PowerDelta <= *before.PowerDelta || w.combatPower(e) != base {
		t.Fatal("bag power preview")
	}
	if ok, msg, _ := w.tryEquip(e, 0); !ok || w.combatPower(e) != base+*after.PowerDelta {
		t.Fatal("equipped power", msg)
	}
}

func TestReforgePity(t *testing.T) {
	w := &World{content: loadTestContent(t), rnd: rand.New(rand.NewPCG(1, 2))}
	hits := func(p int) int {
		n := 0
		for i := 0; i < 1000; i++ {
			s := w.rollReforge(weaponExc, []string{"mpKill"}, "", p)
			if len(s.Pending) != 1 || s.Pending[0] == "mpKill" {
				t.Fatal(s)
			}
			if slices.Contains(w.content.Reforge.High, s.Pending[0]) {
				n++
				if s.Pity != 0 {
					t.Fatal(s)
				}
			} else if s.Pity != min(p+1, w.content.Reforge.PityCap) {
				t.Fatal(s)
			}
		}
		return n
	}
	if hits(w.content.Reforge.PityCap) < hits(0)+250 {
		t.Fatal("pity did not raise premium odds")
	}
}
