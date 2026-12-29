package game

import (
	"sync/atomic"
	"testing"
)

func TestSpriteEvolution(t *testing.T) {
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	e := &Entity{ID: 1, Kind: "player", Class: 1, Level: 60, Name: "keeper"}
	w.entities[1] = e
	w.recompute(e, true)
	p := &e.sprites
	p.Active = 1
	for stage, gate := range w.content.SpriteEvo.Stages {
		q := spriteRequest{"evolve", 1, gate.Gems, stage}
		p.Levels[0] = gate.Level - 1
		e.Inv[0] = Item{TplID: tplBless, Count: gate.Gems}
		if w.spriteAction(e, q) == "" {
			t.Fatal("level bypass")
		}
		p.Levels[0]++
		e.Inv[0].Count--
		if w.spriteAction(e, q) == "" || e.Inv[0].Count != gate.Gems-1 {
			t.Fatal("gem gate/rollback")
		}
		e.Inv[0].Count++
		before := w.spriteBonus(e, 1)
		if msg := w.spriteAction(e, q); msg != "" || w.spriteBonus(e, 1) != before+2 || e.Inv[0].Count != 0 || w.spriteAction(e, q) == "" {
			t.Fatal("evolution", stage, msg)
		}
	}
	if w.spriteAction(e, spriteRequest{"evolve", 1, 4, 3}) == "" || w.snapshots([]int64{1})[0].SpriteStage != 3 {
		t.Fatal("stage cap/AOI")
	}
}

func TestSpriteNursery(t *testing.T) {
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	e := &Entity{ID: 1, Kind: "player", Class: 1, Level: 60, Name: "keeper"}
	w.recompute(e, true)
	c, p := w.content.SpriteEvo, &e.sprites
	action := func(name string, fee int, ok bool) {
		t.Helper()
		if msg := w.spriteAction(e, spriteRequest{name, p.Baby, fee, p.Brood}); (msg == "") != ok {
			t.Fatalf("%s: %s %+v", name, msg, p)
		}
	}
	action("start", 0, false)
	p.Eggs = eggCap - 1
	if !w.dropEgg(e, 100) || w.dropEgg(e, 100) || p.Eggs != eggCap {
		t.Fatal("egg cap")
	}
	action("start", 0, true)
	action("start", 0, false)
	action("hatch", 0, false)
	action("hatch", c.Instant, false)
	e.Gold = c.Instant
	action("hatch", c.Instant, true)
	action("hatch", c.Instant, false)
	id, grade := p.Baby, p.Grade
	action("adopt", 0, true)
	if e.Gold != 0 || p.Levels[id-1] != 1 || p.Quality[id-1] != grade {
		t.Fatal("gold/adopt")
	}
	for i := 0; i < 64; i++ {
		action("start", 0, true)
		p.ReadyAt = 1
		action("hatch", 0, true)
		if p.Baby < 1 || p.Baby > 4 || p.Grade < 1 || p.Grade > 3 {
			t.Fatal("roll", p)
		}
		want := p.Essence + 4*p.Grade
		action("release", 0, true)
		action("release", 0, false)
		if p.Essence != want {
			t.Fatal("essence yield")
		}
	}
	p.Essence = essenceCap
	p.Baby = 1
	p.Grade = 2
	action("release", 0, false)
	action("buy", 0, false)
	action("buy", c.Price, true)
	if e.Inv[0].TplID != tplBless || p.Essence != essenceCap-c.Price || p.Baby != 1 {
		t.Fatal("exchange")
	}
	var restored Entity
	w.applyPlayerData(&restored, w.snapshotPlayer(e))
	if restored.sprites != *p {
		t.Fatal("nursery save")
	}
}
