package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type campfireConfig struct{ Range, Seconds, Exp, Cap int }

func (c *Content) loadCampfire(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var a campfireConfig
	if err := readYAML(path, &a); err != nil {
		return err
	}
	if a.Range < 1 || a.Range > 20 || a.Seconds < 5 || a.Seconds > 600 || a.Exp < 1 || a.Exp > 10000 || a.Cap < a.Exp || a.Cap > 1000000 {
		return fmt.Errorf("campfire.yaml: expected range 1..20, seconds 5..600, exp 1..10000 and cap exp..1000000")
	}
	c.Campfire = a
	return nil
}

type campfireState struct {
	status   proto.Campfire
	group    *party // identity only; never read mutable party fields outside the lock
	since    time.Time
	lastMove time.Time
	day      string
}

// Snapshot eligible players once, before any level-up changes their stats.
func (w *World) tickCampfire(now time.Time) {
	if w.content == nil || w.content.Campfire.Cap == 0 {
		return
	}
	c := w.content.Campfire
	day := dailyDate(now)
	book := w.realm.parties
	groups := make(map[*party][]*Entity)
	book.mu.Lock()
	for _, e := range w.entities {
		if e.Kind != "player" {
			continue
		}
		p := book.byAccount[e.AccountID]
		if p == nil || e.sess == nil {
			e.fire = campfireState{}
			continue
		}
		earned := 0
		if e.ach.Campfire.Day == day {
			earned = e.ach.Campfire.Exp
		}
		f := &e.fire
		if f.group != p || f.day != day {
			*f = campfireState{group: p, day: day, lastMove: e.lastMoveReq}
		}
		f.status = proto.Campfire{Range: c.Range, Seconds: c.Seconds, Exp: c.Exp, Cap: c.Cap, Earned: earned}
		// A short path can finish between two party reports.
		moved := f.lastMove != e.lastMoveReq
		f.lastMove = e.lastMoveReq
		if e.Dead || e.HP <= 0 || moved || e.PathIdx < len(e.Path) || now.Sub(e.LastCombatAt) < 5*time.Second {
			f.since = time.Time{}
			continue
		}
		groups[p] = append(groups[p], e)
	}
	book.mu.Unlock()
	for _, group := range groups {
		for _, e := range group {
			f := &e.fire
			for _, other := range group {
				if other != e && chebyshevXY(e.X, e.Y, other.X, other.Y) <= c.Range {
					f.status.Nearby++
				}
			}
			if f.status.Nearby == 0 || f.status.Earned >= c.Cap {
				f.since = time.Time{}
				continue
			}
			if f.since.IsZero() {
				f.since = now
				continue
			}
			if now.Sub(f.since) < time.Duration(c.Seconds)*time.Second {
				continue
			}
			// No offline catch-up or combat multipliers. Save XP and quota together.
			f.since = now
			gain := min(c.Exp, c.Cap-f.status.Earned)
			f.status.Earned += gain
			e.ach.Campfire = store.CampfireProgress{Day: day, Exp: f.status.Earned}
			leveled := w.applyExp(e, gain)
			e.dirty = true
			w.savePlayer(e)
			w.sendExpGain(e, leveled)
		}
	}
}
