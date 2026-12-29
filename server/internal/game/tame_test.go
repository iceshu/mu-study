package game

import (
	"math/rand/v2"
	gamemap "mirserver/internal/game/map"
	"path/filepath"
	"sync/atomic"
	"testing"
	"time"
)

func TestTameChance(t *testing.T) {
	for skin := 1; skin <= 4; skin++ {
		for hp := 1; hp <= 100; hp++ {
			p := tameChance(hp, 100, skin)
			if hp > 30 && p != 0 || hp <= 30 && (p < 5 || p > 95) || hp > 1 && p > tameChance(hp-1, 100, skin) || skin > 1 && p > tameChance(hp, 100, skin-1) {
				t.Fatal(hp, skin, p)
			}
		}
	}
}
func TestTameLifecycle(t *testing.T) {
	c := loadTestContent(t)
	if len(c.Tame.Sites) < 2 {
		t.Fatal("missing sites")
	}
	for mid := range c.Tame.Sites {
		t.Run(mid, func(t *testing.T) {
			terrain, err := gamemap.Load(filepath.Join(moduleRoot(t), "configs", "maps", mid+".tmj"))
			if err != nil {
				t.Fatal(err)
			}
			w := newWorld(mid, terrain, nil, discardLog(), new(atomic.Int64))
			w.content = c
			w.rnd = rand.New(rand.NewPCG(1, 2))
			now := time.Now()
			w.tickTame(now)
			m := w.wild
			if m == nil || w.snapshots([]int64{m.ID})[0].Wild != m.wildSkin {
				t.Fatal("spawn")
			}
			w.tickTame(m.guardianUntil)
			if w.wild != nil || w.entities[m.ID] != nil {
				t.Fatal("expiry")
			}
			now = w.nextWild
			w.tickTame(now)
			m = w.wild
			e := &Entity{ID: w.allocID(), Kind: "player", Class: 1, X: m.X, Y: m.Y}
			w.recompute(e, true)
			base := e.Def
			e.Inv[0] = Item{TplID: c.Tame.Material, Count: 99}
			attempt := func() { w.tameAction(e, "capture", int(m.ID), "", now) }
			attempt()
			w.applyDamage(nil, m, 0, 10000, now, false)
			e.X += 4
			attempt()
			e.X -= 4
			e.mounts.CaptureDay = dailyDate(now)
			e.mounts.DailyCaptures = c.Tame.Daily
			attempt()
			if e.capturesToday(now.Add(24*time.Hour)) != 0 {
				t.Fatal("daily reset")
			}
			e.mounts.DailyCaptures = 0
			for i := range e.mounts.Stable {
				e.mounts.Stable[i].ID = i + 1
			}
			attempt()
			for i := range e.mounts.Stable {
				e.mounts.Stable[i].ID = 0
			}
			if e.Inv[0].Count != 99 || m.HP != 1 {
				t.Fatal("invalid attempt consumed item or killed wild")
			}
			for i := 0; i < 50 && w.wild != nil; i++ {
				attempt()
			}
			pet := e.captured(1)
			if pet == nil || e.capturesToday(now) != 1 || w.entities[m.ID] != nil || e.Inv[0].Count >= 99 {
				t.Fatal("capture")
			}
			action := func(a string) string { return w.tameAction(e, a, 1, "夜风", now) }
			if action("rename") != "" || action("saddle") != "" || e.Def != base+pet.Defense || action("release") == "" {
				t.Fatal("equip")
			}
			if w.mountAction(e, "summon", pet.Skin, 0) != "" || e.walkSpeed() != tilePerSec*float64(100+pet.Speed)/100 {
				t.Fatal("speed")
			}
			var restored Entity
			w.applyPlayerData(&restored, w.snapshotPlayer(e))
			if restored.mounts != e.mounts || restored.captured(1).Name != "夜风" {
				t.Fatal("save")
			}
			if action("saddle") != "" || action("release") != "" || e.Def != base || e.riding != 0 || e.captured(1) != nil {
				t.Fatal("release")
			}
		})
	}
}
