package game

import (
	"reflect"
	"slices"
	"testing"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func inheritFixture(t *testing.T) (*World, *Entity, proto.InheritReq) {
	w := &World{content: loadTestContent(t)}
	e := &Entity{Kind: "player", AccountID: 1, Gold: 30000}
	e.Inv[0] = Item{TplID: 2, Count: 1, Level: 10, Luck: true, Exc: []string{"atkPct", "add:1", "mpKill", "socket:1", "gem:8101"}}
	e.Inv[1] = Item{TplID: 5, Count: 1, Level: 2, Exc: []string{"excDmg"}}
	e.Inv[2] = Item{TplID: 202, Count: 3}
	return w, e, proto.InheritReq{Action: "preview", Source: 0, Target: 1, Sockets: true}
}

func TestInheritTransfer(t *testing.T) {
	w, e, q := inheritFixture(t)
	before := *e
	v := w.tryInherit(e, q)
	if !v.OK || !reflect.DeepEqual(*e, before) || v.Preview.Gold != 22000 || v.Preview.Count != 3 {
		t.Fatal(v)
	}
	q.Action, q.Token = "confirm", v.Preview.Token
	if res := w.tryInherit(e, q); !res.OK {
		t.Fatal(res)
	}
	a, b := e.Inv[0], e.Inv[1]
	if a.Level != 0 || !a.Luck || !slices.Equal(a.Exc, []string{"add:1", "mpKill"}) || b.Level != 10 || b.Luck || !slices.Equal(b.Exc, []string{"excDmg", "atkPct", "socket:1", "gem:8101"}) || e.Gold != 8000 || !slotEmpty(e.Inv[2]) || w.tryInherit(e, q).OK {
		t.Fatal(e.Inv[:3], e.Gold)
	}
}

func TestInheritNoSocketsAndConsume(t *testing.T) {
	for _, policy := range []string{"reset", "consume"} {
		w, e, q := inheritFixture(t)
		w.content.Inherit.Source = policy
		q.Sockets = false
		v := w.tryInherit(e, q).Preview
		if v == nil || v.Gold != 18000 || v.Count != 2 {
			t.Fatal(v)
		}
		q.Action, q.Token = "confirm", v.Token
		if !w.tryInherit(e, q).OK || !slices.Equal(e.Inv[1].Exc, []string{"excDmg", "atkPct"}) || slotEmpty(e.Inv[0]) != (policy == "consume") || (policy == "reset" && !slices.Equal(e.Inv[0].Exc, []string{"add:1", "mpKill", "socket:1", "gem:8101"})) {
			t.Fatal(policy, e.Inv[:3])
		}
	}
}

func TestInheritAtomic(t *testing.T) {
	w, e, q := inheritFixture(t)
	token := w.tryInherit(e, q).Preview.Token
	reject := func() {
		t.Helper()
		before := *e
		for i := range before.Inv {
			before.Inv[i].Exc = slices.Clone(before.Inv[i].Exc)
		}
		if w.tryInherit(e, q).OK || !reflect.DeepEqual(*e, before) {
			t.Fatal(q, e.Inv[:3])
		}
	}
	q.Target = 0
	reject()
	q.Target = 1
	e.Inv[1].TplID = 14
	reject()
	e.Inv[1].TplID = 5
	e.Inv[1].Exc = []string{"socket:1"}
	reject()
	e.Inv[1].Exc = []string{"gem:8101", "gem:8101", "gem:8101"}
	reject()
	e.Inv[1].Exc = []string{"excDmg"}
	e.Inv[0].Reforge = &store.ReforgeState{Pending: []string{"mpKill"}}
	reject()
	e.Inv[0].Reforge = nil
	q.Action = "confirm"
	reject()
	q.Token = token
	e.Inv[1].Luck = true
	reject()
	e.Inv[1].Luck = false
	q.Sockets = false
	reject()
	q.Sockets = true
	e.Gold = 21999
	reject()
	e.Gold = 30000
	e.Inv[2].Count = 2
	reject()
	e.Inv[2].Count = 3
	w.players = failingBagStore{store.NewMemory()}
	reject()
}
