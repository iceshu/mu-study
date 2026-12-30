package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

type StreakRules struct {
	First      int
	Milestones []proto.StreakReward
}

func (c *Content) loadStreak(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var rules StreakRules
	if err := readYAML(path, &rules); err != nil {
		return err
	}
	if rules.First < 1 || rules.First > 1000000 || len(rules.Milestones) == 0 || len(rules.Milestones) > 3 {
		return fmt.Errorf("%s: invalid first bonus or milestone count", path)
	}
	prev := 1
	for _, m := range rules.Milestones {
		if m.Wins <= prev || m.Wins > 999 || m.Gold < 1 || m.Gold > 1000000 {
			return fmt.Errorf("%s: invalid streak milestone %+v", path, m)
		}
		prev = m.Wins
	}
	c.Streak = rules
	return nil
}

// Called once by the owning instance's guarded settlement, never by a request.
func (w *World) settleStreak(e *Entity, win bool, now time.Time) {
	c := w.content.Streak
	if c.First == 0 {
		return
	}
	p := &e.streak
	if !win {
		if p.Current > 0 {
			p.Current = 0
			e.dirty = true
			w.send(e, proto.CmdS2CSysNotice, 0, proto.SysNotice{Kind: "event", Text: "连胜中断"})
		}
		return
	}
	p.Current++
	p.Best = max(p.Current, p.Best)
	e.dirty = true
	bonus := 0
	text := fmt.Sprintf("%d 连胜", p.Current)
	if day := dailyDate(now); p.Day != day {
		p.Day = day
		bonus = c.First
		text = "今日首胜 · " + text
	}
	for _, m := range c.Milestones {
		if p.Current == m.Wins {
			bonus += m.Gold
		}
	}
	if bonus > 0 {
		e.Gold += bonus
		e.ach.Earned += bonus
		text += fmt.Sprintf(" · 金币 +%d", bonus)
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	}
	w.send(e, proto.CmdS2CSysNotice, 0, proto.SysNotice{Kind: "event", Text: text})
}

func (w *World) onStreak(s *net.Session, f proto.Frame) {
	w.post(func(w *World) {
		e := w.playerOf(s)
		c := w.content.Streak
		v := proto.StreakState{}
		switch {
		case e == nil:
			v.Msg = msgNotInGame
		case c.First == 0:
			v.Msg = "连胜奖励未开放"
		default:
			v.Current, v.Best = e.streak.Current, e.streak.Best
			v.First, v.Claimed = c.First, e.streak.Day == dailyDate(time.Now())
			v.Milestones = c.Milestones
			if w.realm != nil && w.realm.ranks != nil {
				b := w.realm.ranks
				b.mu.RLock()
				v.Board = b.streak
				b.mu.RUnlock()
			}
		}
		_ = s.Send(proto.CmdS2CStreak, f.Seq, v)
	})
}
