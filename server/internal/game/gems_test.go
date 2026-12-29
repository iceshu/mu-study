package game

import (
	"slices"
	"testing"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestGemSocketLifecycle(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	e := &Entity{Kind: "player", Class: 1, Level: 20, Gold: 2000}
	e.Inv[0] = Item{TplID: 2, Count: 1, Exc: []string{"add:1", "socket:1"}}
	e.Inv[1] = Item{TplID: 8101, Count: 4}
	q := proto.GemReq{Action: "socket", ItemID: 2, GemID: 8101}
	if w.tryGem(e, q).OK || e.Inv[1].Count != 4 {
		t.Fatal("legacy metadata opened hole")
	}
	e.Inv[0].Level = 7
	e.Inv[0].Exc = append(e.Inv[0].Exc, "atkPct")
	for i := 0; i < 3; i++ {
		if r := w.tryGem(e, q); !r.OK {
			t.Fatal(r)
		}
	}
	if w.tryGem(e, q).OK || e.Inv[1].Count != 1 {
		t.Fatal("cap")
	}
	e.Inv[0].Level = 6
	var restored Entity
	w.applyPlayerData(&restored, w.snapshotPlayer(e))
	restored.Kind = "player"
	if !slices.Equal(e.Inv[0].Exc, restored.Inv[0].Exc) || w.gemSlots(restored.Inv[0]) != 2 {
		t.Fatal(restored.Inv[0])
	}
	q.Action = "unsocket"
	q.Index = 2
	restored.Gold = 1999
	if w.tryGem(&restored, q).OK {
		t.Fatal("cost")
	}
	restored.Gold = 2000
	if r := w.tryGem(&restored, q); !r.OK || restored.Gold != 0 || restored.Inv[1].Count != 2 || !slices.Equal(restored.Inv[0].Exc, e.Inv[0].Exc[:5]) {
		t.Fatal(r, restored.Inv[:2])
	}
	if w.tryRecycle(&restored, "white_blue").OK {
		t.Fatal("recycled gem gear")
	}
}
func TestGemCombine(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	e := &Entity{Kind: "player"}
	e.Inv[0] = Item{TplID: 8124, Count: 2}
	q := proto.GemReq{Action: "combine", GemID: 8124}
	if w.tryGem(e, q).OK || e.Inv[0].Count != 2 {
		t.Fatal("partial consumption")
	}
	e.Inv[1] = Item{TplID: 8124, Count: 1}
	if !w.tryGem(e, q).OK || e.Inv[0].TplID != 8125 || e.Inv[0].Count != 1 || !slotEmpty(e.Inv[1]) {
		t.Fatal(e.Inv[:2])
	}
	for _, id := range []int{8125, 201, 202, 204, 205} {
		q.GemID = id
		e.Inv[0] = Item{TplID: id, Count: 3}
		if w.tryGem(e, q).OK {
			t.Fatal(id)
		}
	}
	if len(w.rollGem(nil, 0)) != 0 || len(w.rollGem(nil, 100)) != 1 {
		t.Fatal("drop rates")
	}
}
func TestGemStats(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	e := &Entity{Kind: "player", Class: 1, Level: 20, Equip: map[string]Item{"weapon": {TplID: 2, Count: 1, Level: 11}, "armor": {TplID: 3, Count: 1, Level: 3}}}
	w.recompute(e, true)
	base := *e
	power := w.combatPower(e)
	it := e.Equip["weapon"]
	it.Exc = []string{"gem:8101", "gem:8111", "gem:8121"}
	e.Equip["weapon"] = it
	it = e.Equip["armor"]
	it.Exc = []string{"gem:8131", "gem:8135"}
	e.Equip["armor"] = it
	w.recompute(e, true)
	if e.Atk-base.Atk != 4 || e.Def-base.Def != 3 || e.MaxHP-base.MaxHP != 30 || w.critRatePct(e) != 1 || e.Gear.ExcellentCount != 0 || w.combatPower(e)-power != 144 {
		t.Fatal(e.Atk-base.Atk, e.Def-base.Def, e.MaxHP-base.MaxHP, e.Gear, w.combatPower(e)-power)
	}
}
func TestGemSQLiteAndFullBag(t *testing.T) {
	w, e, _, _, _ := marketFixture(t)
	w.players = w.realm.marketDB
	e.Kind = "player"
	fillBag(e, 1)
	e.Inv[0] = Item{TplID: 2, Count: 1, Level: 7, Luck: true, Exc: []string{"gem:8102"}}
	e.Inv[1] = Item{TplID: 8102, Count: 1}
	q := proto.GemReq{Action: "socket", ItemID: 2, GemID: 8102}
	if res := w.tryGem(e, q); !res.OK {
		t.Fatal(res)
	}
	loaded := &Entity{Kind: "player", AccountID: e.AccountID}
	if ok, err := w.loadPlayerInto(loaded); !ok || err != nil || !loaded.Inv[0].Luck || !slices.Equal(loaded.Inv[0].Exc, []string{"gem:8102", "gem:8102"}) || !slotEmpty(loaded.Inv[1]) {
		t.Fatal(err, loaded.Inv[:2])
	}
	loaded.Inv[1] = Item{TplID: 1, Count: 1}
	q.Action = "unsocket"
	if res := w.tryGem(loaded, q); res.Msg != msgBagFull || loaded.Gold != e.Gold || !slices.Equal(loaded.Inv[0].Exc, e.Inv[0].Exc) {
		t.Fatal(res)
	}
}

func TestGemMarket(t *testing.T) {
	w, s, b, _, _ := marketFixture(t)
	for i, it := range []Item{{TplID: 8101, Count: 3}, {TplID: 2, Count: 1, Level: 7, Exc: []string{"gem:8132", "gem:8132"}}} {
		s.Inv[0] = it
		q := marketRequest{Action: "list", Hours: 24, Price: 101, Item: store.MailAttachment{TplID: it.TplID, Count: it.Count, Level: it.Level, Exc: it.Exc}}
		if r := w.market(s, q); !r.OK {
			t.Fatal(r)
		}
		r := w.market(b, marketRequest{Action: "browse"})
		if len(r.Rows) != 1 {
			t.Fatal(r)
		}
		if !w.market(b, marketRequest{Action: "buy", ID: r.Rows[0].ID}).OK || b.Inv[i].TplID != it.TplID || b.Inv[i].Count != it.Count || !slices.Equal(b.Inv[i].Exc, it.Exc) {
			t.Fatal(b.Inv[:2])
		}
	}
}
