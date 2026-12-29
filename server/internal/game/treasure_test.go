package game

import (
	"context"
	"math/rand/v2"
	"reflect"
	"sync/atomic"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestTreasureJourney(t *testing.T) {
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	w.rnd = rand.New(rand.NewPCG(37, 19))
	c := &w.content.Treasure
	c.Ambush, c.Advanced, c.Cap = 100, 100, 2
	now := time.Date(2026, 12, 30, 15, 59, 59, 0, time.UTC)
	e := &Entity{ID: 500, Kind: "player"}
	e.X, e.Y = w.terrain.Spawn()
	w.addItem(e, Item{TplID: tplTreasure, Count: 2})
	open := func(id int) {
		t.Helper()
		if msg := w.openTreasure(e, id, now); msg != "" {
			t.Fatal(msg)
		}
	}
	dig := func(stage int) {
		t.Helper()
		s := e.ach.Treasure
		if _, ok := w.terrain.FindPath(e.X, e.Y, s.X, s.Y); !ok || !w.IsWalkable(s.X, s.Y) || w.inSafeZone(s.X, s.Y) || s.Stage != stage {
			t.Fatal(s)
		}
		before := e.Gold
		w.digTreasure(e, now)
		if e.Gold != before || e.ach.Treasure != s {
			t.Fatal("remote dig")
		}
		e.X, e.Y = s.X, s.Y
		if msg, hit := w.digTreasure(e, now); !hit || e.Gold == before {
			t.Fatal(msg)
		}
	}
	open(tplTreasure)
	if w.openTreasure(e, tplTreasure, now) == "" || bagCount(e, tplTreasure) != 1 {
		t.Fatal("overwrote map")
	}
	dig(1)
	if bagCount(e, tplAdvanced) != 1 || bagCount(e, tplBless) != 1 || bagCount(e, 101) != 1 || len(w.entities) == 0 {
		t.Fatal("loot/guards")
	}
	for _, m := range w.entities {
		if m.SpawnIdx != -1 || m.TargetID != e.ID {
			t.Fatal(m)
		}
		w.tickMonster(m, now.Add(4*time.Minute))
	}
	if len(w.entities) != 0 {
		t.Fatal("guardian leak")
	}
	open(tplAdvanced)
	dig(1)
	s := e.ach.Treasure
	e.X, e.Y = s.X, s.Y
	if msg, _ := w.digTreasure(e, now); msg != "今日挖宝次数已用完" || e.ach.Treasure != s {
		t.Fatal(msg, s)
	}
	now = now.Add(time.Second)
	e.X, e.Y = w.terrain.Spawn()
	dig(2)
	dig(3)
	if e.Gold != 10*c.Gold || bagCount(e, tplBless) != 10 || e.ach.Treasure.Stage != 0 || w.openTreasure(e, tplTreasure, now) == "" {
		t.Fatal(e.ach.Treasure, e.Gold)
	}
}

func TestTreasureAtomicSave(t *testing.T) {
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	w.content.Treasure.Ambush = 100
	db := store.NewMemory()
	w.players = failingBagStore{db}
	e := &Entity{ID: 11, AccountID: 11, Kind: "player", Level: 10}
	e.X, e.Y = w.terrain.Spawn()
	w.addItem(e, Item{TplID: tplTreasure, Count: 1})
	before := *e
	if ok, _, _ := w.tryUseItem(e, tplTreasure); ok || !reflect.DeepEqual(before, *e) {
		t.Fatal("failed reveal consumed map")
	}
	w.players = db
	if ok, msg, count := w.tryUseItem(e, tplTreasure); !ok || count != 0 {
		t.Fatal(msg, count)
	}
	data, err := db.LoadPlayer(context.Background(), 11)
	if err != nil || data.Achievements.Treasure != e.ach.Treasure {
		t.Fatal("missing persisted spot", err)
	}
	w.players = failingBagStore{db}
	e.X, e.Y = e.ach.Treasure.X, e.ach.Treasure.Y
	before = *e
	if msg, hit := w.digTreasure(e, time.Now()); msg != "保存失败，请重试" || hit || !reflect.DeepEqual(before, *e) || len(w.entities) > 0 {
		t.Fatal("failed dig had side effects", msg)
	}
}

func TestTreasureDrops(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	w.content.Treasure.Elite, w.content.Treasure.Boss = 100, 100
	for _, m := range []MonsterTpl{{Rank: "elite"}, {Boss: true}, {Rank: "normal"}} {
		count := 0
		w.rollItems(m, nil, func(i Item) {
			if i.TplID == tplTreasure {
				count++
			}
		})
		if (count == 1) != (m.Rank != "normal") {
			t.Fatal(m.Rank, count)
		}
	}
}
