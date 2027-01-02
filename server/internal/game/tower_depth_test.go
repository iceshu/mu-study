package game

import (
	"context"
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestTowerDepthAndLedger(t *testing.T) {
	for _, best := range []int{0, 9, 10, 19, 100, 117, 10001} {
		w := &World{content: loadTestContent(t)}
		s := proto.TowerState{Best: best}
		w.towerEncounter(&s)
		if s.Entry != best-best%10+1 || s.PreviewEnemy == "" || s.Milestone != s.Entry+9 {
			t.Fatalf("checkpoint %+v", s)
		}
	}
	if towerDepth(100).HP != 0 || towerDepth(101).Name == towerDepth(111).Name || towerDepth(131).HP <= towerDepth(101).HP {
		t.Fatal("depth rotation")
	}
	w := &World{content: loadTestContent(t), log: discardLog()}
	e := &Entity{Kind: "player", Level: 30}
	e.tower.Best = 109
	for i := 0; i < 2; i++ {
		w.tower = &towerRun{cfg: w.content.Tower, floor: 110, remaining: 1}
		towerKill(w, nil, e)
		if towerBalance(e.tower) != 165 {
			t.Fatal("milestone replay minted seals")
		}
	}
}

func TestTowerShopSQLite(t *testing.T) {
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, t.TempDir()+"/tower.db")
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	a, err := db.Create(ctx, "collector", "test", 1)
	if err != nil {
		t.Fatal(err)
	}
	w := &World{content: loadTestContent(t), players: db, log: discardLog()}
	e := &Entity{Kind: "player", Name: "collector", Level: 30, AccountID: a.ID, BagCapacity: 1}
	e.tower.Best = 20
	buy := func(id int) { w.towerAction(e, proto.TowerRequest{Action: "buy", Tpl: id}) }
	buy(38)
	buy(999)
	if e.tower.Spent != 0 || e.Inv[0].TplID != 0 {
		t.Fatal("invalid or unaffordable offer")
	}
	buy(37)
	p, err := db.LoadPlayer(ctx, a.ID)
	if err != nil || towerBalance(p.Tower) != 0 || len(p.Inventory) != 1 || p.Inventory[0].TplID != 37 {
		t.Fatalf("save: %+v %v", p.Tower, err)
	}
	e.tower.Best = 100
	e.towerPrice(w.content.Tower, time.Now().Add(24*time.Hour))
	buy(38)
	if towerBalance(e.tower) != 120 || e.Inv[0].TplID != 37 {
		t.Fatal("rollover/full bag changed balance")
	}
	e.Inv[0] = Item{}
	db.Close()
	buy(38)
	if towerBalance(e.tower) != 120 || e.Inv[0].TplID != 0 || e.codex.Items[38] {
		t.Fatal("failed save published purchase")
	}
}
