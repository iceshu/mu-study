package game

import (
	"encoding/json"
	"fmt"
	"os"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

func (c *Content) loadAFK(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg struct{ History int }
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if cfg.History < 1 || cfg.History > 30 {
		return fmt.Errorf("%s: history must be 1..30", path)
	}
	c.AFKHistory = cfg.History
	return nil
}

// Only boundaries come from the client. World events update gross gains in
// memory; completed entries are immutable, newest first, safe for snapshots.
type afkSession struct {
	started time.Time
	proto.AFKReport
}

func (w *World) afkAction(e *Entity, action string, now time.Time) proto.AFKState {
	state := proto.AFKState{Action: action}
	switch {
	case e == nil:
		state.Msg = msgNotInGame
	case w.content == nil || w.content.AFKHistory == 0:
		state.Msg = "挂机报告未开放"
	default:
		limit := w.content.AFKHistory
		switch action {
		case "start":
			if e.afk == nil && !e.Dead {
				e.afk = &afkSession{started: now}
			}
		case "stop":
			if a := e.afk; a != nil {
				a.End = now.Unix()
				a.Seconds = max(0, int(now.Sub(a.started)/time.Second))
				e.afkHistory = append([]proto.AFKReport{a.AFKReport}, e.afkHistory[:min(limit-1, len(e.afkHistory))]...)
				e.afk = nil
				e.dirty = true
				state.History = e.afkHistory
			}
		case "history":
			state.History = e.afkHistory[:min(limit, len(e.afkHistory))]
		default:
			state.Msg = "未知操作"
		}
	}
	return state
}

func (w *World) onAFK(s *net.Session, f proto.Frame) {
	var req proto.AFKRequest
	if json.Unmarshal(f.Payload, &req) != nil {
		return
	}
	w.post(func(w *World) {
		state := w.afkAction(w.playerOf(s), req.Action, time.Now())
		_ = s.Send(proto.CmdS2CAFK, f.Seq, state)
	})
}
