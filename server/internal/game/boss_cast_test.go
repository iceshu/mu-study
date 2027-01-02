package game

import (
	"fmt"
	"testing"
	"time"
)

func TestBossPhases(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		now := time.Now()
		b := w.spawnMonster(13, 20, 20, -1, 0)
		p := &Entity{ID: w.allocID(), Kind: "player", X: 21, Y: 20, HP: 10000, MaxHP: 10000}
		w.entities[p.ID] = p
		w.grid.Add(p.ID, p.X, p.Y)
		defer func() { w.grid.Remove(p.ID); delete(w.entities, p.ID) }()
		b.TargetID = p.ID
		b.HP = b.MaxHP*70/100 + 1
		w.tickMonster(b, now)
		if b.bossCast != nil {
			return fmt.Errorf("early phase")
		}
		b.HP--
		w.tickMonster(b, now)
		c := b.bossCast
		if c == nil || c.phase != 2 || len(c.adds) != 2 || len(c.zones) != 1 {
			return fmt.Errorf("70%%: %+v", c)
		}
		hp := p.HP
		w.tickMonster(b, c.impact.Add(-time.Millisecond))
		if p.HP != hp {
			return fmt.Errorf("hit before deadline")
		}
		p.X = 24
		w.tickMonster(b, c.impact)
		if p.HP != hp {
			return fmt.Errorf("dodge ignored")
		}
		b.HP = b.MaxHP * 40 / 100
		w.tickMonster(b, c.impact.Add(time.Millisecond))
		if c.phase != 3 || len(c.zones) != 2 || c.zones[1].X != 24 || len(c.adds) != 2 {
			return fmt.Errorf("40%%: %+v", c)
		}
		p.X = 23
		w.tickMonster(b, c.impact)
		if hp-p.HP != b.Atk*3/2 {
			return fmt.Errorf("overlap damage %d atk %d", hp-p.HP, b.Atk)
		}
		w.killMonster(w.entities[c.adds[0]], p, now)
		if p.ach.Kills != 0 {
			return fmt.Errorf("summon paid rewards")
		}
		w.startReturn(b)
		if b.bossCast != nil || w.entities[c.adds[1]] != nil {
			return fmt.Errorf("leash did not clean up")
		}
		b.HP = b.MaxHP / 4
		w.tickMonster(b, now)
		if b.bossCast == nil || b.bossCast.phase != 3 || len(b.bossCast.adds) != 2 {
			return fmt.Errorf("skipped threshold lost summons")
		}
		w.despawnMonsterQuiet(b)
		return nil
	})
}
