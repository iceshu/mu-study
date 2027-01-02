package game

import (
	"context"
	"fmt"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestArenaBand(t *testing.T) {
	rows := make([]store.ArenaRow, 50)
	for i := range rows {
		rows[i].ID = int64(i + 1)
		rows[i].Points = 5000 - i*100
	}
	for _, me := range []int{0, 21, 49} {
		got := arenaSample(rows, me, 5, func(n int) int { return n - 1 })
		seen := map[int64]bool{}
		if len(got) != 3 {
			t.Fatal(got)
		}
		for _, a := range got {
			if a.ID == rows[me].ID || seen[a.ID] || abs(a.Rank-1-me) > 5 {
				t.Fatal(got)
			}
			if a.WinDelta != arenaDelta(rows[me].Points, a.Points, true) || a.LossDelta != arenaDelta(rows[me].Points, a.Points, false) {
				t.Fatalf("incorrect preview for rank %d: %+v", me+1, a)
			}
			seen[a.ID] = true
		}
	}
	if len(arenaSample(rows[:1], 0, 5, nil)) != 0 {
		t.Fatal("self match")
	}
}
func TestArenaPointsPriceAndTiers(t *testing.T) {
	if arenaDelta(1000, 1000, true) != 16 || arenaDelta(1000, 1000, false) != -8 || arenaDelta(500, 2000, true) != 22 || arenaDelta(2000, 500, false) != -12 {
		t.Fatal("elo bounds")
	}
	c := loadTestContent(t).Arena
	var e Entity
	now := time.Date(2026, 1, 1, 23, 59, 0, 0, shanghai)
	for i := 0; i < 5; i++ {
		if left, fee := e.arenaPrice(c, now); left != 5-i || fee != 0 {
			t.Fatal(left, fee)
		}
		e.arenaUsage.Used++
	}
	if left, fee := e.arenaPrice(c, now); left != 0 || fee != 5000 {
		t.Fatal(left, fee)
	}
	if left, fee := e.arenaPrice(c, now.Add(time.Minute)); left != 5 || fee != 0 {
		t.Fatal(left, fee)
	}
	for rank, gold := range map[int]int{1: 50000, 2: 20000, 10: 20000, 11: 10000, 51: 5000, 101: 0} {
		if c.reward(rank) != gold {
			t.Fatal(rank)
		}
	}
}
func TestArenaWindow(t *testing.T) {
	db, err := store.OpenSQLite(context.Background(), filepath.Join(t.TempDir(), "window.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	for i := int64(1); i <= 30; i++ {
		if err := db.ArenaSnapshot(store.PlayerData{AccountID: i}, "2026-01-01"); err != nil {
			t.Fatal(err)
		}
	}
	start, rows, err := db.ArenaWindow(20, 3)
	if err != nil || start != 16 || len(rows) != 7 || rows[3].ID != 20 {
		t.Fatal(start, rows, err)
	}
}

func TestArenaMirrorAndSettlement(t *testing.T) {
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, filepath.Join(t.TempDir(), "arena.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { db.Close() })
	a, err := db.Create(ctx, "challenger", "hash", 1)
	if err != nil {
		t.Fatal(err)
	}
	b, err := db.Create(ctx, "defender", "hash", 1)
	if err != nil {
		t.Fatal(err)
	}
	r := eventRealmWithMail(t, db)
	home := r.World("lorencia")
	sess := &net.Session{}
	r.mu.Lock()
	r.route[sess.ID()] = home
	r.mu.Unlock()
	var duel *World
	callWorld(t, home, func(w *World) error {
		p := eventPlayer(w, "challenger", 50, 55)
		p.sess = sess
		p.AccountID = a.ID
		p.Class = 1
		p.Gold = 5000
		p.PKCount = 3
		w.bySession[sess.ID()] = p.ID
		w.publishDefense(p)
		d := &Entity{AccountID: b.ID, Class: 1, Name: "defender", Level: 30, Kind: "player", SkillLevel: map[int]int{101: 2}, Equip: map[string]Item{"wings": {TplID: 401}}}
		w.recompute(d, true)
		w.afterGearChange(d, "wings")
		d.SkillLevel[101] = 1
		delete(d.Equip, "wings")
		q := proto.ArenaRequest{Action: "challenge", Target: b.ID}
		w.arenaAction(p, q, 1)
		if p.arenaUsage.Used != 0 {
			return fmt.Errorf("accepted unoffered target")
		}
		choices := p.arenaChoices
		w.arenaAction(p, proto.ArenaRequest{Action: "season", Target: b.ID}, 1)
		if choices != p.arenaChoices || p.arenaUsage.Used != 0 {
			return fmt.Errorf("season query changed challenge state")
		}
		p.arenaUsage.Used = 5
		w.arenaAction(p, q, 2)
		if p.arenaUsage.Used != 5 {
			return fmt.Errorf("accepted stale fee")
		}
		q.Fee = 5000
		w.arenaAction(p, q, 3)
		r.mu.Lock()
		duel = r.route[sess.ID()]
		r.mu.Unlock()
		if duel == home || duel == nil {
			return fmt.Errorf("handoff failed")
		}
		return nil
	})
	callWorld(t, duel, func(w *World) error {
		p := w.playerOf(sess)
		bot := w.duel.bot
		if p.Gold != 0 || p.arenaUsage.Used != 6 || bot.Name != "defender" || bot.SkillLevel[101] != 2 || bot.Equip["wings"].TplID != 401 || !w.IsWalkable(bot.X, bot.Y) {
			return fmt.Errorf("bad snapshot or fee")
		}
		now := time.Now().Add(4 * time.Second)
		p.HP = 10000 // isolate the cast check from random critical damage
		w.relocate(bot, p.X, p.Y+1)
		w.tickArena(now)
		if bot.SkillCD[101].IsZero() {
			return fmt.Errorf("bot did not cast learned skill")
		}
		w.applyDamage(p, bot, 0, 1000000, now, false)
		live := r.arenaBroadcasts(bot.ID)
		if len(live) != 1 || live[0].Score != [2]int{1, 0} || !w.duel.exit.IsZero() || p.honor.Earned != 0 || p.HP != p.MaxHP || bot.HP != bot.MaxHP {
			return fmt.Errorf("premature settlement or bad live reset: %+v", live)
		}
		w.applyDamage(bot, p, 0, 1000000, now, false)
		if p.HP != p.MaxHP {
			return fmt.Errorf("intermission damage")
		}
		now = now.Add(3 * time.Second)
		w.tickArena(now)
		w.applyDamage(bot, p, 0, 1000000, now, false)
		if w.duel.score != [2]int{1, 1} || !w.duel.exit.IsZero() {
			return fmt.Errorf("missing decider")
		}
		now = now.Add(3 * time.Second)
		w.tickArena(now)
		w.applyDamage(p, bot, 0, 1000000, now, false)
		w.finishArena(false, now)
		if w.duel.score != [2]int{2, 1} || r.arenaBroadcasts(0)[0].Result != "胜利" {
			return fmt.Errorf("series not final")
		}
		if me := w.arenaSeasonBoard(a.ID, now)["me"].(arenaPlace); me.Points != 16 || me.Rank != 1 {
			return fmt.Errorf("season should count first win once: %+v", me)
		}
		if p.streak.Current != 1 || p.Gold != w.content.Streak.First {
			return fmt.Errorf("incorrect first win: %+v gold=%d", p.streak, p.Gold)
		}
		if p.honor.Balance != 10 || p.honor.Earned != 10 {
			return fmt.Errorf("arena victory should award honor exactly once: %+v", p.honor)
		}
		if p.PKCount != 3 || p.Dead || w.duel.exit.IsZero() {
			return fmt.Errorf("unexpected death or PK")
		}
		w.tickArena(now.Add(5 * time.Second))
		return nil
	})
	_, rows, err := db.ArenaWindow(0, 50)
	if err != nil || len(rows) != 2 || rows[0].ID != a.ID || rows[0].Points != 1016 || rows[1].Points != 984 {
		t.Fatal(rows, err)
	}
	callWorld(t, home, func(w *World) error {
		p := w.playerOf(sess)
		if len(r.arenaBroadcasts(0)) != 0 {
			return fmt.Errorf("stale arena broadcast")
		}
		if p == nil || p.Invulnerable {
			return fmt.Errorf("failed to restore player after match")
		}
		p.Gold = 5000
		w.arenaAction(p, proto.ArenaRequest{Action: "refresh"}, 4)
		w.arenaAction(p, proto.ArenaRequest{Action: "challenge", Target: b.ID, Fee: 5000}, 5)
		r.mu.Lock()
		duel = r.route[sess.ID()]
		r.mu.Unlock()
		if duel == nil || duel == home {
			return fmt.Errorf("second admission failed")
		}
		return nil
	})
	callWorld(t, duel, func(w *World) error {
		p := w.playerOf(sess)
		p.Inv[0] = Item{TplID: 401, Count: 1}
		now := time.Now()
		w.applyDamage(w.duel.bot, p, 0, 1000000, now, false)
		if w.duel.score != [2]int{0, 1} || p.streak.Current != 1 {
			return fmt.Errorf("lost series too early")
		}
		now = w.duel.deadline
		w.tickArena(now)
		if w.duel.score != [2]int{0, 2} {
			return fmt.Errorf("timeout not scored")
		}
		if p.streak.Current != 0 || p.streak.Best != 1 {
			return fmt.Errorf("incorrect streak after defeat: %+v", p.streak)
		}
		if p.honor.Earned != 10 {
			return fmt.Errorf("arena loss changed honor: %+v", p.honor)
		}
		if p.Dead || p.PKCount != 3 || p.Inv[0].TplID != 401 || p.HP < 1 {
			return fmt.Errorf("arena loss triggered normal death")
		}
		w.tickArena(now.Add(5 * time.Second))
		return nil
	})
	_, rows, err = db.ArenaWindow(0, 50)
	if err != nil || len(rows) != 2 || rows[0].Points != 1008 || rows[1].Points != 992 {
		t.Fatal(rows, err)
	}
	progress, err := db.Ladder(ladderSeason(time.Now()), a.ID)
	if err != nil || progress.Score != 15 || progress.Peak != 25 {
		t.Fatal("ladder must count each duel once", progress, err)
	}
	tomorrow := time.Now().AddDate(0, 0, 1)
	r.arenaBoard(tomorrow)
	r.arenaBoard(tomorrow)
	mails, err := db.ListMails(ctx, a.ID, 10)
	// The same refresh can also deliver monthly ladder mail.
	if err != nil {
		t.Fatal(err)
	}
	daily := 0
	for _, m := range mails {
		if m.Sender == "竞技场" {
			daily++
			if m.Attachments[0].Gold != 50000 {
				t.Fatal(m)
			}
		}
	}
	if daily != 1 {
		t.Fatal(mails, err)
	}
}
