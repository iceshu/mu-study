package game

import (
	"context"
	"fmt"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestLoadWorldBossesConfig(t *testing.T) {
	bosses, err := LoadWorldBosses(filepath.Join(moduleRoot(t), "configs", "events.yaml"))
	if err != nil {
		t.Fatal(err)
	}
	if len(bosses) != 1 || bosses[0].ID != "dark_overlord" || bosses[0].MonsterTpl != 60 {
		t.Fatalf("bosses %+v", bosses)
	}
	b := bosses[0]
	if b.Map != "lorencia" || b.X != 50 || b.Y != 35 || b.EverySec != 3600 || b.OffsetSec != 300 || b.AnnounceSec != 60 {
		t.Fatalf("schedule %+v", b)
	}
	if len(b.Rewards) != 3 || b.Rewards[0].Rank != 1 || len(b.Rewards[0].Items) != 3 || b.Rewards[0].Gold != 50000 {
		t.Fatalf("rewards %+v", b.Rewards)
	}
	c, err := LoadContent(filepath.Join(moduleRoot(t), "configs"))
	if err != nil {
		t.Fatal(err)
	}
	m := c.Monsters[60]
	if m.ID != "dark_overlord" || !m.Boss || !m.Event || m.HP != 50000 {
		t.Fatalf("monster 60 %+v", m)
	}
}

// N5: world Boss dark_overlord must drop life/seed gems at rates ≤ bless (201).
func TestDarkOverlordDropsLifeAndSeedGems(t *testing.T) {
	c, err := LoadContent(filepath.Join(moduleRoot(t), "configs"))
	if err != nil {
		t.Fatal(err)
	}
	m := c.Monsters[60]
	if m.ID != "dark_overlord" {
		t.Fatalf("monster 60 id=%q", m.ID)
	}
	chance := map[int]float64{}
	for _, d := range m.Drops {
		chance[d.TplID] = d.Chance
	}
	bless, ok := chance[201]
	if !ok || bless <= 0 {
		t.Fatalf("missing bless drop: %+v", m.Drops)
	}
	want := []int{204, 205}
	for _, tpl := range want {
		ch, ok := chance[tpl]
		if !ok || ch <= 0 {
			t.Fatalf("tpl %d missing from dark_overlord drops %+v", tpl, m.Drops)
		}
		if ch > bless {
			t.Fatalf("tpl %d chance %.3f exceeds bless(201) %.3f", tpl, ch, bless)
		}
	}
}

func TestWorldBossCycleSpawn(t *testing.T) {
	d := WorldBossDef{EverySec: 100, OffsetSec: 10, AnnounceSec: 5}
	origin := time.Unix(1_700_000_000, 0)
	at := func(s int) time.Time { return origin.Add(secs(s)) }
	if got := d.cycleSpawn(origin, at(0)); !got.Equal(at(10)) {
		t.Fatalf("before first got %v", got.Sub(origin))
	}
	if got := d.cycleSpawn(origin, at(10)); !got.Equal(at(10)) {
		t.Fatalf("at first got %v", got.Sub(origin))
	}
	if got := d.cycleSpawn(origin, at(109)); !got.Equal(at(10)) {
		t.Fatalf("t=109 got %v", got.Sub(origin))
	}
	if got := d.cycleSpawn(origin, at(110)); !got.Equal(at(110)) {
		t.Fatalf("t=110 got %v", got.Sub(origin))
	}
}

func TestWorldBossDamageRankRewards(t *testing.T) {
	db, err := store.OpenSQLite(context.Background(), filepath.Join(t.TempDir(), "wb.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	var accIDs [3]int64
	for i, name := range []string{"wb1", "wb2", "wb3"} {
		acc, err := db.Create(context.Background(), name, "hash", 1)
		if err != nil {
			t.Fatal(err)
		}
		accIDs[i] = acc.ID
		if err := db.SavePlayer(context.Background(), store.PlayerData{
			AccountID: acc.ID, Name: name, Class: 1, Level: 50, HP: 200, MP: 50,
			MapID: "lorencia", X: 50, Y: 35,
		}); err != nil {
			t.Fatal(err)
		}
	}
	r := eventRealmWithMail(t, db)
	def := WorldBossDef{
		ID: "dark_overlord", Name: "暗黑魔王", MonsterTpl: 60,
		Map: "lorencia", X: 50, Y: 35,
		EverySec: 3600, OffsetSec: 0, AnnounceSec: 0,
		Rewards: []WorldBossReward{
			{Rank: 1, Items: []int{201, 202, 203}, Gold: 50000, Exp: 8000},
			{Rank: 2, Items: []int{201, 202}, Gold: 30000, Exp: 5000},
			{Rank: 3, Items: []int{201}, Gold: 15000, Exp: 3000},
		},
	}
	m := newWorldBossManager(r, []WorldBossDef{def}, time.Now().Add(-time.Second))
	w := r.World("lorencia")
	if w == nil {
		t.Fatal("lorencia missing")
	}
	done := make(chan struct{})
	w.post(func(w *World) {
		defer close(done)
		w.OnDamage = func(w *World, attacker, target *Entity, amount int) {
			m.noteDamage(attacker, target, amount)
		}
		w.OnKill = func(w *World, mob, killer *Entity) {
			m.onKill(w, mob, killer)
		}
	})
	<-done

	cycle := def.cycleSpawn(m.origin, time.Now())
	m.spawn(def, cycle)
	callWorld(t, w, func(w *World) error {
		var boss *Entity
		for _, e := range w.entities {
			if e.Kind == "monster" && e.TplID == 60 {
				boss = e
				break
			}
		}
		if boss == nil {
			return fmt.Errorf("boss not spawned")
		}
		players := make([]*Entity, 3)
		for i, name := range []string{"wb1", "wb2", "wb3"} {
			p := &Entity{ID: w.allocID(), Name: name, Kind: "player", X: 50, Y: 35, AccountID: accIDs[i], Class: 1}
			initPlayer(p)
			p.Level = 50
			w.recompute(p, true)
			w.entities[p.ID] = p
			w.grid.Add(p.ID, p.X, p.Y)
			players[i] = p
		}
		now := time.Now()
		// Damage ranking: p0 > p1 > p2
		w.applyDamage(players[0], boss, 0, 3000, now, false)
		w.applyDamage(players[1], boss, 0, 2000, now, false)
		w.applyDamage(players[2], boss, 0, 1000, now, false)
		// Finish the boss.
		w.applyDamage(players[0], boss, 0, boss.HP, now, false)
		if w.entities[boss.ID] != nil {
			return fmt.Errorf("boss still alive hp=%d", boss.HP)
		}
		if players[0].Gold < 50000 || players[1].Gold < 30000 || players[2].Gold < 15000 {
			return fmt.Errorf("gold ranks %d/%d/%d", players[0].Gold, players[1].Gold, players[2].Gold)
		}
		if bagCount(players[0], 201) < 1 || bagCount(players[0], 202) < 1 || bagCount(players[0], 203) < 1 {
			return fmt.Errorf("rank1 items bless=%d soul=%d chaos=%d", bagCount(players[0], 201), bagCount(players[0], 202), bagCount(players[0], 203))
		}
		if bagCount(players[1], 201) < 1 || bagCount(players[1], 202) < 1 || bagCount(players[1], 203) != 0 {
			return fmt.Errorf("rank2 items unexpected")
		}
		if bagCount(players[2], 201) < 1 || bagCount(players[2], 202) != 0 {
			return fmt.Errorf("rank3 items unexpected")
		}
		return nil
	})
}

func TestWorldBossBagFullUsesMail(t *testing.T) {
	db, err := store.OpenSQLite(context.Background(), filepath.Join(t.TempDir(), "wb-mail.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	acc, err := db.Create(context.Background(), "wbfull", "hash", 1)
	if err != nil {
		t.Fatal(err)
	}
	if err := db.SavePlayer(context.Background(), store.PlayerData{
		AccountID: acc.ID, Name: "wbfull", Class: 1, Level: 50, HP: 200, MP: 50,
		MapID: "lorencia", X: 50, Y: 35,
	}); err != nil {
		t.Fatal(err)
	}
	r := eventRealmWithMail(t, db)
	def := WorldBossDef{
		ID: "dark_overlord", Name: "暗黑魔王", MonsterTpl: 60,
		Map: "lorencia", X: 50, Y: 35, EverySec: 3600, OffsetSec: 0,
		Rewards: []WorldBossReward{{Rank: 1, Items: []int{201}, Gold: 100, Exp: 10}},
	}
	m := newWorldBossManager(r, []WorldBossDef{def}, time.Now().Add(-time.Second))
	w := r.World("lorencia")
	done := make(chan struct{})
	w.post(func(w *World) {
		defer close(done)
		w.OnDamage = func(w *World, attacker, target *Entity, amount int) { m.noteDamage(attacker, target, amount) }
		w.OnKill = func(w *World, mob, killer *Entity) { m.onKill(w, mob, killer) }
	})
	<-done

	m.spawn(def, def.cycleSpawn(m.origin, time.Now()))
	callWorld(t, w, func(w *World) error {
		var boss *Entity
		for _, e := range w.entities {
			if e.Kind == "monster" && e.TplID == 60 {
				boss = e
				break
			}
		}
		if boss == nil {
			return fmt.Errorf("no boss")
		}
		hero := &Entity{ID: w.allocID(), Name: "wbfull", Kind: "player", X: 50, Y: 35, AccountID: acc.ID, Class: 1}
		initPlayer(hero)
		fillBag(hero, 1)
		w.entities[hero.ID] = hero
		w.grid.Add(hero.ID, hero.X, hero.Y)
		now := time.Now()
		w.applyDamage(hero, boss, 0, 100, now, false)
		w.applyDamage(hero, boss, 0, boss.HP, now, false)
		if bagCount(hero, 201) != 0 {
			return fmt.Errorf("bag should stay full")
		}
		mails, err := db.ListMails(context.Background(), acc.ID, 10)
		if err != nil || len(mails) < 1 {
			return fmt.Errorf("expected mail, got %+v err=%v", mails, err)
		}
		found := false
		for _, mail := range mails {
			for _, a := range mail.Attachments {
				if a.TplID == 201 {
					found = true
				}
			}
		}
		if !found {
			return fmt.Errorf("bless not in mail attachments %+v", mails)
		}
		return nil
	})
}
