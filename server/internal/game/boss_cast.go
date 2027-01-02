package game

import (
	"mirserver/internal/proto"
	"time"
)

type bossCast struct {
	phase        int
	impact, next time.Time
	zones        []proto.BossZone
	adds         []int64
}

func (w *World) endBossCast(e *Entity) {
	c := e.bossCast
	if c == nil {
		return
	}
	e.bossCast = nil
	if len(c.zones) > 0 {
		w.broadcastAt(e.X, e.Y, proto.CmdS2CBossCast, proto.BossCast{EntityID: e.ID})
	}
	for _, id := range c.adds {
		if a := w.entities[id]; a != nil && a.bossOwner == e.ID {
			w.despawnMonsterQuiet(a)
		}
	}
}

// Returns true while the boss is committed to a burst instead of chasing or swinging.
func (w *World) tickBossCast(e, target *Entity, now time.Time) bool {
	if e.MaxHP <= 0 || e.HP <= 0 {
		return false
	}
	if e.bossCast == nil {
		if e.HP*100 > 70*e.MaxHP {
			return false
		}
		e.bossCast = &bossCast{phase: 1}
	}
	c := e.bossCast
	if len(c.zones) > 0 {
		if now.Before(c.impact) {
			return true
		}
		for _, p := range w.entities {
			if p.Kind != "player" || p.Dead || p.HP <= 0 || w.inSafeZone(p.X, p.Y) {
				continue
			}
			for _, z := range c.zones {
				dx, dy := p.X-z.X, p.Y-z.Y
				if dx*dx+dy*dy <= z.Radius*z.Radius {
					w.applyDamage(e, p, 0, max(1, e.Atk*3/2-p.Def), now, false)
					break // overlapping circles never double hit
				}
			}
		}
		c.zones = nil
		c.next = now.Add(6 * time.Second)
		if c.phase == 3 {
			c.next = now.Add(3 * time.Second)
		}
		return true
	}
	entering := c.phase == 1 || (c.phase == 2 && e.HP*100 <= 40*e.MaxHP)
	if entering {
		// A single large hit still triggers the summons, but goes directly to enrage.
		if c.phase == 1 {
			for _, offset := range []int{-2, 2} {
				x, y, ok := w.randomWalkable(e.X+offset, e.Y, 1)
				if !ok {
					x, y = e.X, e.Y
				}
				if a := w.spawnWithOwner(1, x, y, -1, 0, "暗影侍从", e); a != nil {
					c.adds = append(c.adds, a.ID)
				}
			}
		}
		c.phase = 2
		if e.HP*100 <= 40*e.MaxHP {
			c.phase = 3
		}
	} else if now.Before(c.next) {
		return false
	}
	e.Path, e.PathIdx, e.frac = nil, 0, 0
	ms := 2000
	c.zones = []proto.BossZone{{X: e.X, Y: e.Y, Radius: 3}}
	if c.phase == 3 {
		ms = 1500
		c.zones = append(c.zones, proto.BossZone{X: target.X, Y: target.Y, Radius: 2})
	}
	c.impact = now.Add(time.Duration(ms) * time.Millisecond)
	w.broadcastAt(e.X, e.Y, proto.CmdS2CBossCast, proto.BossCast{EntityID: e.ID, Name: e.Name, Phase: c.phase, Transition: entering, WindupMS: ms, Zones: c.zones})
	return true
}
