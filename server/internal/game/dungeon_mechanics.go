package game

import (
	"fmt"
	"math"
	"time"

	"mirserver/internal/proto"
)

type dungeonRating struct {
	Grade         string
	Seconds, Gold int
}

type dungeonMechanics struct {
	WaveWarning, GuardHP, TrapInterval, TrapWarning, TrapDamage int
	Ratings                                                     []dungeonRating
}

func (m *dungeonMechanics) validate(d DungeonConfig) error {
	if m == nil {
		return nil // older configs and other dungeon modes
	}
	if len(d.Waves) < 3 || d.Waves[len(d.Waves)-2].Count != 1 ||
		m.GuardHP <= 100 || m.GuardHP > 1000 || m.WaveWarning < 1 || m.WaveWarning > 10 ||
		m.TrapWarning < 1 || m.TrapWarning >= m.TrapInterval || m.TrapInterval >= d.Seconds ||
		m.TrapDamage < 1 || m.TrapDamage > 100 || len(m.Ratings) != 3 {
		return fmt.Errorf("party_dungeon.yaml: invalid mechanics or gate wave")
	}
	prev, gold := m.WaveWarning*(len(d.Waves)-1), 1000001
	for i, r := range m.Ratings {
		if r.Grade != []string{"S", "A", "B"}[i] || r.Seconds <= prev || r.Gold < 1 || r.Gold >= gold {
			return fmt.Errorf("party_dungeon.yaml: invalid rating %d", i)
		}
		prev, gold = r.Seconds, r.Gold
	}
	if prev != d.Seconds {
		return fmt.Errorf("party_dungeon.yaml: ratings must cover timer")
	}
	return nil
}

type dungeonEvents struct {
	spawnAt, warnAt, strikeAt time.Time
	traps                     []proto.TrapTile
	elapsed                   int
	rating                    dungeonRating
}

func (d *dungeonRun) rate(now time.Time) (int, dungeonRating) {
	elapsed := max(0, d.cfg.Seconds-int(d.ends.Sub(now)/time.Second))
	if d.cfg.Mechanics != nil {
		for _, r := range d.cfg.Mechanics.Ratings {
			if elapsed <= r.Seconds {
				return elapsed, r
			}
		}
	}
	return elapsed, dungeonRating{}
}

func (d *dungeonRun) stage(w *World, wave int) string {
	name := w.content.Monsters[d.cfg.Waves[wave-1].Mob].Name
	switch wave {
	case len(d.cfg.Waves) - 1:
		return "守门将 · " + name
	case len(d.cfg.Waves):
		return "首领 · " + name
	}
	return name
}

func (d *dungeonRun) describe(w *World, s *proto.DungeonState, now time.Time) {
	if d.cfg.Mechanics == nil || d.wave == 0 {
		return
	}
	wave := d.wave
	if !d.spawnAt.IsZero() {
		wave++
		s.SpawnIn = max(1, int(math.Ceil(d.spawnAt.Sub(now).Seconds())))
	}
	s.Stage = d.stage(w, wave)
	if len(d.traps) > 0 {
		s.Traps = d.traps
		s.StrikeIn = max(1, int(math.Ceil(d.strikeAt.Sub(now).Seconds())))
	}
	_, r := d.rate(now)
	s.Grade, s.Bonus = r.Grade, r.Gold
}

// Use the entry snapshot, never the current wall clock, for both preview and damage.
func dungeonHazard(name string) (string, [][2]int) {
	cross := [][2]int{{0, 0}, {1, 0}, {-1, 0}, {0, 1}, {0, -1}}
	diagonals := [][2]int{{1, 1}, {1, -1}, {-1, 1}, {-1, -1}}
	switch name {
	case "铁壁":
		return "方阵 · 退两格", append(cross, diagonals...)
	case "狂怒":
		return "长十字 · 斜走", append(cross, [2]int{2, 0}, [2]int{-2, 0}, [2]int{0, 2}, [2]int{0, -2})
	case "血月":
		return "斜阵 · 直走", append(cross[:1], diagonals...)
	}
	return "", cross
}

// Snapshot a pattern at each living player's tile. Overlap is one hit, and
// moving after the warning never moves the target. Clear cancels a pending hit.
func (w *World) tickTraps(now time.Time, players []*Entity) {
	d := w.dungeon
	m := d.cfg.Mechanics
	if m == nil || d.remaining == 0 {
		return
	}
	if !d.strikeAt.IsZero() {
		if now.Before(d.strikeAt) {
			return
		}
		for _, e := range players {
			for _, tile := range d.traps {
				if !e.Dead && e.X == tile.X && e.Y == tile.Y {
					w.resolveDamage(nil, e, 0, max(1, e.MaxHP*m.TrapDamage/100), now, false, false, false)
					break
				}
			}
		}
		d.traps = nil
		d.strikeAt = time.Time{}
		d.nextPush = time.Time{}
	}
	if d.warnAt.IsZero() {
		d.warnAt = d.ends.Add(time.Duration(m.TrapInterval-m.TrapWarning-d.cfg.Seconds) * time.Second)
	}
	if now.Before(d.warnAt) {
		return
	}
	_, offsets := dungeonHazard(d.affix.Name)
	seen := map[proto.TrapTile]bool{}
	for _, e := range players {
		if e.Dead {
			continue
		}
		for _, p := range offsets {
			t := proto.TrapTile{X: e.X + p[0], Y: e.Y + p[1]}
			if !seen[t] && w.IsWalkable(t.X, t.Y) {
				d.traps = append(d.traps, t)
				seen[t] = true
			}
		}
	}
	d.warnAt = now.Add(time.Duration(m.TrapInterval) * time.Second)
	if len(d.traps) > 0 {
		d.strikeAt = now.Add(time.Duration(m.TrapWarning) * time.Second)
		d.nextPush = time.Time{}
	}
}
