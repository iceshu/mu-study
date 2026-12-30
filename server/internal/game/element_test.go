package game

import (
	"mirserver/internal/proto"
	"slices"
	"testing"
)

func TestElementWeaknessAndNeutral(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	a := &Entity{Kind: "player", Equip: map[string]Item{}}
	for _, tc := range []struct {
		kind         string
		id           int
		weapon, tint string
		want         int
	}{
		{"monster", 1, "fire", "fire", 125}, {"monster", 2, "ice", "ice", 125}, {"monster", 6, "lightning", "lightning", 125}, {"monster", 3, "poison", "poison", 125},
		{"monster", 1, "ice", "", 100}, {"monster", 110, "fire", "", 100}, {"monster", 1, "", "", 100}, {"player", 1, "fire", "", 100},
	} {
		a.Equip["weapon"] = Item{TplID: 2, Count: 1, Exc: []string{"element:" + tc.weapon}}
		got, key := w.elementalDamage(a, &Entity{Kind: tc.kind, TplID: tc.id}, 100)
		if got != tc.want || key != tc.tint {
			t.Errorf("%+v got %d %s", tc, got, key)
		}
	}
}

func TestElementAttuneCostAndRelog(t *testing.T) {
	w, e, _, _, _ := marketFixture(t)
	w.players = w.realm.marketDB
	e.Kind = "player"
	e.Equip = map[string]Item{"weapon": {TplID: 2, Count: 1, Exc: []string{"atkPct"}}}
	v := w.inventorySyncOf(e).Equip[0].Attune
	q := proto.AttuneReq{Element: "fire", Token: v.Token}
	e.Gold = v.Gold - 1
	if w.tryAttune(e, q).OK || e.Gold != v.Gold-1 {
		t.Fatal("insufficient gold")
	}
	e.Gold = 2 * v.Gold
	if !w.tryAttune(e, q).OK || e.Gold != v.Gold || w.tryAttune(e, q).OK {
		t.Fatal("first charge or stale quote")
	}
	q.Token = w.elementView(e.Equip["weapon"]).Token
	if w.tryAttune(e, q).OK {
		t.Fatal("same element")
	}
	q.Element = "void"
	if w.tryAttune(e, q).OK || e.Gold != v.Gold {
		t.Fatal("invalid element charged")
	}
	q.Element = "ice"
	if !w.tryAttune(e, q).OK || e.Gold != 0 {
		t.Fatal("switch cost")
	}
	loaded := &Entity{Kind: "player", AccountID: e.AccountID}
	if ok, err := w.loadPlayerInto(loaded); !ok || err != nil || loaded.Gold != 0 || !slices.Equal(loaded.Equip["weapon"].Exc, []string{"atkPct", "element:ice"}) {
		t.Fatal(ok, err, loaded.Equip)
	}
}
