package game

import (
	"fmt"
	"time"
)

// Match-local state, owned by the Loren tick loop. Never expose live maps.
type battlefront struct {
	point      battleOutpost
	paid       map[int64]bool
	pointHonor map[int64]int
	runs       map[int64]map[int64]bool
}

type battleOutpost struct {
	warFlag
	Until   int64 `json:"until"`
	Rate    int   `json:"rate"`
	Reward  int   `json:"reward"`
	Guarded bool  `json:"guarded"`
}

func (b *battlefront) outpostSnapshot() *battleOutpost {
	p := b.point
	if p.Until == 0 {
		return nil
	}
	return &p
}

// Alternate lanes every minute. Unlike the permanent flags, this point
// scores only with a living, uncontested garrison. Pay once per account/round.
func (a *guildWar) advanceOutpost(players []*Entity, now time.Time, honor bool) {
	round := int(now.Sub(a.start) / time.Minute)
	until := a.start.Add(time.Duration(round+1) * time.Minute).Unix()
	p := &a.point
	if p.Until != until {
		*p = battleOutpost{warFlag: warFlag{X: 40, Y: 32 + 16*(round%2)}, Until: until, Rate: 2 * a.cfg.Hold}
		a.paid = make(map[int64]bool)
		if honor {
			p.Reward = 5
		}
	}
	p.Contested, p.Guarded = false, false
	var guards []*Entity
	for _, e := range players {
		dx, dy := e.X-p.X, e.Y-p.Y
		if e.Dead || e.warGuild == 0 || dx*dx+dy*dy > a.cfg.Radius*a.cfg.Radius {
			continue
		}
		if len(guards) > 0 && guards[0].warGuild != e.warGuild {
			p.Contested = true
			break
		}
		guards = append(guards, e)
	}
	if len(guards) == 0 || p.Contested {
		p.Challenger, p.Progress = 0, 0
		return
	}
	id := guards[0].warGuild
	if id != p.Owner {
		if id != p.Challenger {
			p.Challenger, p.Progress = id, 0
		}
		p.Progress++
		if p.Progress < a.cfg.Capture {
			return
		}
		p.Owner = id
		for _, e := range guards {
			if e.AccountID == 0 || a.paid[e.AccountID] || p.Reward == 0 {
				continue
			}
			a.paid[e.AccountID] = true
			if a.pointHonor == nil {
				a.pointHonor = make(map[int64]int)
			}
			a.pointHonor[e.AccountID] += p.Reward
			e.gainHonor(p.Reward)
		}
	}
	p.Challenger, p.Progress, p.Guarded = 0, 0, true
	a.score[id] += p.Rate
}

// Repeated kills of one opponent cannot inflate a streak. A shutdown and
// a milestone on the same kill are announced in a single world message.
func (b *battlefront) recordRun(k, v *Entity) string {
	if k.AccountID == 0 || v.AccountID == 0 || k.AccountID == v.AccountID {
		return ""
	}
	ended := len(b.runs[v.AccountID])
	delete(b.runs, v.AccountID)
	if b.runs == nil {
		b.runs = make(map[int64]map[int64]bool)
	}
	run := b.runs[k.AccountID]
	if run == nil {
		run = make(map[int64]bool)
		b.runs[k.AccountID] = run
	}
	text := ""
	if ended >= 3 {
		text = fmt.Sprintf("战场 · %s 终结了 %s 的 %d 连杀！", k.Name, v.Name, ended)
	}
	if !run[v.AccountID] {
		run[v.AccountID] = true
		if n := len(run); n == 3 || n == 5 || n%10 == 0 {
			text += fmt.Sprintf("战场 · %s 达成 %d 连杀！", k.Name, n)
		}
	}
	return text
}
