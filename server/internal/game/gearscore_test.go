package game

import (
	"reflect"
	"testing"
)

func TestGearScoreCompare(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	e := &Entity{}
	initPlayer(e)
	w.equipStarter(e)
	e.Inv[0] = Item{TplID: 1, Count: 1, Level: 2, Luck: true, Exc: []string{"excDmg", "add:1"}}
	e.Inv[1] = e.Equip["weapon"]
	e.Inv[2] = Item{TplID: 101, Count: 2}
	e.Inv[3] = Item{TplID: 19, Count: 1}
	e.Inv[4] = Item{TplID: 18, Count: 1}
	delete(e.Equip, "helmet")
	worn := e.Equip["armor"]
	worn.Level = 1
	e.Equip["armor"] = worn
	sync := w.inventorySyncOf(e)
	s := sync.Slots
	if !sync.GearScore || s[0].Score != 35+70+40+60+40 || *s[0].ScoreDelta != 210 || *s[1].ScoreDelta != 0 || s[2].ScoreDelta != nil || *s[3].ScoreDelta != -35 || *s[4].ScoreDelta != s[4].Score {
		t.Fatalf("scores: %+v", s[:5])
	}
	for _, piece := range sync.Equip {
		if piece.Score == 0 {
			t.Fatal("missing worn score")
		}
	}
	w.content.GearScore = nil
	if w.inventorySyncOf(e).Slots[0].ScoreDelta != nil {
		t.Fatal("disabled compare")
	}
	if res, _ := w.gearAction(e, "best"); res.OK {
		t.Fatal("disabled action")
	}
}

func TestGearScoreBestAndSort(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	e := &Entity{}
	initPlayer(e)
	w.equipStarter(e)
	e.BagCapacity = 48
	for i := range bagItems(e) {
		e.Inv[i] = Item{TplID: 101, Count: 1}
	}
	old := e.Equip["weapon"]
	e.Inv[0] = Item{TplID: 1, Count: 1, Level: 1}
	e.Inv[1] = Item{TplID: 1, Count: 1, Level: 3, Pity: 1}
	e.Inv[2] = Item{TplID: 1, Count: 1, Level: 3, Pity: 2}
	e.Inv[3] = Item{TplID: 3, Count: 1, Level: 15} // insufficient attributes
	for i := 4; i <= 5; i++ {
		tpl := w.content.Items[1]
		tpl.TplID = 900 + i
		if i == 4 {
			tpl.Classes = []int{2}
		} else {
			tpl.ReqLevel = 999
		}
		w.content.Items[tpl.TplID] = tpl
		e.Inv[i] = Item{TplID: tpl.TplID, Count: 1, Level: 15}
	}
	e.Inv[47] = Item{TplID: 19, Count: 1, Level: 2}
	e.Inv[48] = Item{TplID: 1, Count: 1, Level: 15}
	e.Dead = true
	for _, a := range []string{"best", "sort"} {
		if r, _ := w.gearAction(e, a); r.OK {
			t.Fatal("dead")
		}
	}
	e.Dead = false
	if r, _ := w.gearAction(e, "best"); !r.OK || e.Equip["weapon"].Pity != 1 || e.Equip["armor"].Level != 2 || !reflect.DeepEqual(e.Inv[1], old) || !e.dirty {
		t.Fatalf("best %+v: %+v", r, e.Equip)
	}
	before := e.Inv
	if r, _ := w.gearAction(e, "best"); r.OK || !reflect.DeepEqual(before, e.Inv) {
		t.Fatal("tie or downgrade")
	}
	e.Inv[0] = Item{}
	if r, _ := w.gearAction(e, "sort"); !r.OK || e.Inv[0].Level != 15 || e.Inv[47].Count != 0 || e.Inv[48].Level != 15 {
		t.Fatal("sort boundaries")
	}
	for i := 1; i < 48; i++ {
		if w.gearScore(e.Inv[i]) > w.gearScore(e.Inv[i-1]) {
			t.Fatal("sort order")
		}
	}
}
