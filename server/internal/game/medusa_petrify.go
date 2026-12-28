package game

import (
	"mirserver/internal/proto"
	"time"
)

func petrified(e *Entity, now time.Time) bool {
	return e != nil && now.Before(e.PetrifiedUntil)
}

// Engagement arms the first full interval. A quiet monster never pre-charges.
func (w *World) tickPetrifyGaze(e *Entity, gaze *PetrifyGazeTpl, now time.Time) {
	if e == nil || e.Dead || e.HP <= 0 || gaze == nil || gaze.IntervalSec <= 0 || gaze.DurationSec <= 0 {
		return
	}
	target := w.entities[e.TargetID]
	engaged := target != nil && target.Kind == "player" && !target.Dead && target.HP > 0
	if !engaged && w.nearestPlayer(e, gaze.TriggerRange) == nil {
		e.NextGaze = time.Time{}
		return
	}
	interval := time.Duration(gaze.IntervalSec * float64(time.Second))
	if e.NextGaze.IsZero() {
		e.NextGaze = now.Add(interval)
		return
	}
	if now.Before(e.NextGaze) {
		return
	}
	e.NextGaze = now.Add(interval)
	w.broadcastAt(e.X, e.Y, proto.CmdS2CMonsterGaze, proto.MonsterGaze{EntityID: e.ID, X: e.X, Y: e.Y, Radius: gaze.Radius})
	until := now.Add(time.Duration(gaze.DurationSec * float64(time.Second)))
	for _, p := range w.entities {
		if p == nil || p.Kind != "player" || p.Dead || p.HP <= 0 || chebyshevXY(e.X, e.Y, p.X, p.Y) > gaze.Radius {
			continue
		}
		if p.PetrifiedUntil.Before(until) {
			p.PetrifiedUntil = until
		}
		p.Path = nil
		p.PathIdx = 0
		p.frac = 0
		w.send(p, proto.CmdS2CAttrSync, 0, w.attrSyncAt(p, now))
	}
}

func (w *World) expirePetrify(now time.Time) {
	for _, e := range w.entities {
		if e == nil || e.PetrifiedUntil.IsZero() || petrified(e, now) {
			continue
		}
		e.PetrifiedUntil = time.Time{}
		w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncAt(e, now))
	}
}
