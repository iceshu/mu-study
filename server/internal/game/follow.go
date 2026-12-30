package game

import (
	"encoding/json"
	"fmt"
	"os"
	"slices"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

type FollowConfig struct {
	Distance int `yaml:"distance"`
	Leash    int `yaml:"leash"`
}

func (c *Content) loadFollow(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	if err := readYAML(path, &c.Follow); err != nil {
		return err
	}
	f := c.Follow
	if f.Distance < 1 || f.Distance > 4 || f.Leash <= f.Distance || f.Leash > 32 {
		return fmt.Errorf("%s: require distance 1..4 and distance < leash <= 32", path)
	}
	return nil
}

func (w *World) onFollow(sess *net.Session, f proto.Frame) {
	var req proto.FollowReq
	if json.Unmarshal(f.Payload, &req) != nil || req.Enabled == nil {
		return
	}
	w.post(func(w *World) {
		if e := w.playerOf(sess); e != nil {
			w.setFollow(e, *req.Enabled, time.Now())
		}
	})
}

func (b *partyBook) followLeader(account int64) int64 {
	b.mu.Lock()
	defer b.mu.Unlock()
	if p := b.byAccount[account]; p != nil && p.leader != account {
		return p.leader
	}
	return 0
}

func (w *World) setFollow(e *Entity, on bool, now time.Time) {
	if !on {
		if e.followID != 0 {
			w.stopFollow(e, "已停止跟随")
		} else {
			w.send(e, proto.CmdS2CFollow, 0, proto.FollowState{})
		}
		return
	}
	if e.followID != 0 {
		w.send(e, proto.CmdS2CFollow, 0, proto.FollowState{Enabled: true})
		return
	}
	if w.realm == nil || w.content == nil || w.content.Follow.Distance == 0 {
		w.send(e, proto.CmdS2CFollow, 0, proto.FollowState{Msg: "跟随未开放"})
		return
	}
	if !canFollow(e, now) {
		w.send(e, proto.CmdS2CFollow, 0, proto.FollowState{Msg: "战斗或异常状态，无法跟随"})
		return
	}
	// Bound repeated searches for unreachable leaders, without throttling stops.
	if now.Before(e.nextFollowStart) {
		w.send(e, proto.CmdS2CFollow, 0, proto.FollowState{Msg: "请稍后再试"})
		return
	}
	account := w.realm.parties.followLeader(e.AccountID)
	if account != 0 {
		for _, leader := range w.entities {
			if leader != nil && leader.Kind == "player" && leader.AccountID == account {
				e.followID = leader.ID
				w.stepFollow(e, now, true)
				return
			}
		}
	}
	w.send(e, proto.CmdS2CFollow, 0, proto.FollowState{Msg: "请与队长在同一地图组队"})
}

func (w *World) stopFollow(e *Entity, msg string) {
	if e.followID == 0 {
		return
	}
	e.followID = 0
	w.followPath(e, nil, msg)
}

func (w *World) followPath(e *Entity, path []Point, msg string) {
	e.setPath(path, false)
	move := e.moveResult(0, true, "")
	w.send(e, proto.CmdS2CFollow, 0, proto.FollowState{Enabled: e.followID != 0, Msg: msg, Move: &move})
	// A one-point path also interrupts a remote tween when we stop.
	route := append([]Point{{X: e.X, Y: e.Y}}, path...)
	packet := proto.EntityMove{EntityID: e.ID, Path: toProtoPath(route), Speed: e.Speed}
	for _, id := range w.grid.Neighbors9(e.X, e.Y) {
		if id != e.ID {
			w.sendID(id, proto.CmdS2CEntityMove, 0, packet)
		}
	}
}

func canFollow(e *Entity, now time.Time) bool {
	return !e.Dead && e.HP > 0 && !petrified(e, now) && !now.Before(e.DashUntil) && now.Sub(e.LastCombatAt) >= 4*time.Second
}

func (w *World) stepFollow(e *Entity, now time.Time, start bool) {
	// A denied start must not interrupt unrelated manual movement.
	fail := func(msg string) {
		if start {
			e.nextFollowStart = now.Add(500 * time.Millisecond)
			e.followID = 0
			w.send(e, proto.CmdS2CFollow, 0, proto.FollowState{Msg: msg})
		} else {
			w.stopFollow(e, msg)
		}
	}
	leader := w.entities[e.followID]
	cfg := w.content.Follow
	switch {
	case leader == nil || leader.Dead || leader.HP <= 0 || w.realm.parties.followLeader(e.AccountID) != leader.AccountID:
		fail("队长不可用，停止跟随")
		return
	case !canFollow(e, now):
		fail("战斗或异常状态，无法跟随")
		return
	}
	d := chebyshevXY(e.X, e.Y, leader.X, leader.Y)
	if d > cfg.Leash {
		fail("队长距离过远")
		return
	}
	msg := ""
	if start {
		msg = "正在跟随队长，移动或战斗时停止"
	}
	if d <= cfg.Distance {
		if start || e.PathIdx < len(e.Path) {
			w.followPath(e, nil, msg)
		}
		return
	}
	if !start && e.PathIdx < len(e.Path) && w.IsWalkable(e.Path[e.PathIdx].X, e.Path[e.PathIdx].Y) {
		return
	}
	path := w.followRoute(Point{X: e.X, Y: e.Y}, Point{X: leader.X, Y: leader.Y}, cfg)
	if len(path) == 0 {
		fail("没有可通行的跟随路线")
		return
	}
	w.followPath(e, path, msg)
}

// Bounded BFS to the first tile in range. Include live event gates in
// collision checks and commit only a short segment before tracking again.
func (w *World) followRoute(from, to Point, cfg FollowConfig) []Point {
	queue := []Point{from}
	prev := map[Point]Point{from: from}
	for i := 0; i < len(queue); i++ {
		p := queue[i]
		for _, dir := range [...]Point{{X: 1}, {X: -1}, {Y: 1}, {Y: -1}, {X: 1, Y: 1}, {X: 1, Y: -1}, {X: -1, Y: 1}, {X: -1, Y: -1}} {
			q := Point{X: p.X + dir.X, Y: p.Y + dir.Y}
			if _, seen := prev[q]; seen || !w.IsWalkable(q.X, q.Y) || !w.IsWalkable(p.X, q.Y) || !w.IsWalkable(q.X, p.Y) {
				continue
			}
			d := chebyshevXY(q.X, q.Y, to.X, to.Y)
			if d > cfg.Leash {
				continue
			}
			prev[q] = p
			if d <= cfg.Distance {
				var path []Point
				for q != from {
					path = append(path, q)
					q = prev[q]
				}
				slices.Reverse(path)
				return path[:min(4, len(path))]
			}
			queue = append(queue, q)
		}
	}
	return nil
}
