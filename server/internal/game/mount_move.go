package game

import (
	"time"

	"mirserver/internal/proto"
)

const (
	mountCapacity = 100
	sprintCost    = 40
	sprintSeconds = 3
	jumpDuration  = 250 * time.Millisecond
	jumpCost      = 20
	rideRecovery  = 10
	rideAttackPct = 90
	rideTakenPct  = 95
	unseatPct     = 20
)

// Transient, shared across saddles. Zero debt means a fresh rider is full.
type mountEffort struct {
	spent            int
	sprint, recovery float64 // seconds of boost remaining / banked rest
}

func mountedDamage(src, dst *Entity, amount int) int {
	if src != nil && src.riding != 0 {
		amount = max(1, amount*rideAttackPct/100)
	}
	if dst.riding != 0 {
		amount = max(1, amount*rideTakenPct/100)
	}
	return amount
}

func (w *World) advanceRide(e *Entity, dt float64) {
	r := &e.rideEffort
	if r.sprint > 0 {
		boosted := min(dt, r.sprint)
		e.advance(boosted)
		dt -= boosted
		r.sprint -= boosted
		if r.sprint < 1e-9 {
			r.sprint = 0
			w.syncRide(e)
			w.sendMounts(e, 0, "")
		}
	}
	e.advance(dt)
	if r.spent == 0 {
		return
	}
	r.recovery += dt
	if seconds := int(r.recovery + 1e-9); seconds > 0 {
		r.spent = max(0, r.spent-seconds*rideRecovery)
		r.recovery -= float64(seconds)
		if r.spent == 0 {
			r.recovery = 0
		}
		if e.riding != 0 {
			w.sendMounts(e, 0, "")
		}
	}
}

func (w *World) rideMove(e *Entity, action string, now time.Time) string {
	if e.riding == 0 || w.equippedMount(e).ID != e.riding || w.instance || w.dungeon != nil || e.PKMode || petrified(e, now) || now.Before(e.DashUntil) {
		return "当前无法骑乘移动"
	}
	r := &e.rideEffort
	switch action {
	case "sprint":
		if r.sprint > 0 || r.spent+sprintCost > mountCapacity {
			return "疾驰中或体力不足"
		}
		r.spent += sprintCost
		r.sprint = sprintSeconds
		w.syncRide(e)
	case "jump":
		if r.spent+jumpCost > mountCapacity {
			return "体力不足"
		}
		end, ok := w.jumpLanding(e)
		if !ok {
			return "请靠近地下城独立矮石，确保对侧可落地"
		}
		r.spent += jumpCost
		start := Point{X: e.X, Y: e.Y}
		w.stopFollow(e, "")
		e.setPath(nil, false)
		e.DashUntil = now.Add(jumpDuration)
		e.X, e.Y = end.X, end.Y
		entered, left := w.grid.Move(e.ID, e.X, e.Y)
		w.emitVisibility(e, entered, left)
		w.broadcastAt(e.X, e.Y, proto.CmdS2CEntityMove, proto.EntityMove{EntityID: e.ID, Path: toProtoPath([]Point{start, end}), Speed: 2 / jumpDuration.Seconds(), MountJump: true})
	default:
		return "无效操作"
	}
	return ""
}

// Only the isolated boulders of the shared dungeon are low. Never vault a
// continuous wall, dynamic gate or map edge. No client-supplied destination.
func (w *World) jumpLanding(e *Entity) (Point, bool) {
	if w.mapID != "dungeon" || !w.IsWalkable(e.X, e.Y) {
		return Point{}, false
	}
	for _, d := range []Point{{X: 1}, {X: -1}, {Y: 1}, {Y: -1}} {
		mid := Point{X: e.X + d.X, Y: e.Y + d.Y}
		if w.terrain.IsWalkable(mid.X, mid.Y) || w.blockers[mid] {
			continue
		}
		end := Point{X: mid.X + d.X, Y: mid.Y + d.Y}
		if w.IsWalkable(end.X, end.Y) && w.IsWalkable(mid.X+d.Y, mid.Y+d.X) && w.IsWalkable(mid.X-d.Y, mid.Y-d.X) {
			return end, true
		}
	}
	return Point{}, false
}
