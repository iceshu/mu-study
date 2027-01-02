package game

import (
	"mirserver/internal/proto"
	"slices"
	"testing"
)

func TestLockedReroll(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	e := &Entity{Kind: "player", Gold: 8000}
	e.Inv[0] = Item{TplID: 2, Count: 1, Exc: []string{"atkPct", "mpKill", "gem:8101"}}
	e.Inv[1] = Item{TplID: 201, Count: 4}
	q := proto.ReforgeReq{Action: "preview", ItemID: 2, Lock: "atkPct", Token: w.reforgeView(e.Inv[0]).Token}
	if r := w.tryReforge(e, q); !r.OK {
		t.Fatal(r)
	}
	v := w.reforgeView(e.Inv[0])
	q.Action = "reroll"
	q.Token = v.Token
	q.Lock = ""
	if w.tryReforge(e, q).OK || e.Gold != 4000 {
		t.Fatal("lock bypass")
	}
	q.Lock = v.Lock
	if r := w.tryReforge(e, q); !r.OK {
		t.Fatal(r)
	}
	next := w.reforgeView(e.Inv[0])
	if !slices.Contains(next.Pending, q.Lock) || slices.Contains(next.Pending, "mpKill") || slices.Equal(next.Pending, v.Pending) || e.Gold != 0 || !slotEmpty(e.Inv[1]) {
		t.Fatal(next, e.Gold)
	}
	q.Action = "confirm"
	if w.tryReforge(e, q).OK {
		t.Fatal("old preview accepted")
	}
	q.Token = next.Token
	if !w.tryReforge(e, q).OK || !slices.Equal(e.Inv[0].Exc[:2], next.Pending) || e.Inv[0].Exc[2] != "gem:8101" {
		t.Fatal(e.Inv[0])
	}
}

func TestExtractAllAtomic(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	e := &Entity{Kind: "player", Gold: 6000}
	orig := []string{"atkPct", "gem:8101", "socket:1", "gem:8101", "gem:8132"}
	e.Inv[0] = Item{TplID: 2, Count: 1, Exc: slices.Clone(orig)}
	for i := 2; i < bagCapacity(e); i++ {
		e.Inv[i] = Item{TplID: 2, Count: 1}
	}
	q := proto.GemReq{Action: "extractAll", ItemID: 2, Expected: []int{8101, 8101, 8132}}
	if r := w.tryGem(e, q); r.OK || r.Msg != msgBagFull || !slotEmpty(e.Inv[1]) || !slices.Equal(e.Inv[0].Exc, orig) || e.Gold != 6000 {
		t.Fatal(r)
	}
	e.Inv[2] = Item{}
	q.Expected[2] = 8101
	if w.tryGem(e, q).OK || !slotEmpty(e.Inv[1]) {
		t.Fatal("stale extraction")
	}
	q.Expected[2] = 8132
	if r := w.tryGem(e, q); !r.OK || e.Gold != 0 || e.Inv[1].TplID != 8101 || e.Inv[1].Count != 2 || e.Inv[2].TplID != 8132 || !slices.Equal(e.Inv[0].Exc, []string{"atkPct", "socket:1"}) {
		t.Fatal(r, e.Inv[:3])
	}
	if w.tryGem(e, q).OK {
		t.Fatal("replayed")
	}
}

func TestGearThresholds(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	e := &Entity{Kind: "player", Class: 1, Level: 50, Str: 80, Equip: map[string]Item{"helmet": {TplID: 30, Count: 1}, "weapon": {TplID: 1, Count: 1}, "armor": {TplID: 19, Count: 1}}}
	e.Inv[0] = Item{TplID: 31, Count: 1}
	e.Inv[1] = Item{TplID: 14, Count: 1}
	s := w.inventorySyncOf(e).Slots
	c := s[0].SetChanges
	if len(c) != 2 || c[0].Before != 2 || c[0].After != 1 || c[0].Stats["hp"] != 10 || c[1].After != 2 || c[1].Stats["atk"] != 4 || len(s[1].SetChanges) != 0 || e.Equip["armor"].TplID != 19 {
		t.Fatal(c)
	}
	for _, d := range []struct {
		s      proto.DungeonState
		target int
	}{{proto.DungeonState{}, 350}, {proto.DungeonState{Raid: true}, 1500}, {proto.DungeonState{Couple: true}, 600}} {
		w.dungeonScore(e, &d.s)
		if d.s.ScoreTarget != d.target || d.s.WornScore != 35+64+72 || d.s.Locked {
			t.Fatal(d.s)
		}
	}
}
