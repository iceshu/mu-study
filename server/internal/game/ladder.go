package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type LadderConfig struct {
	Win, Loss, Series, Grace, Decay int
	Divisions                       []proto.LadderDivision
}

func (c *Content) loadLadder(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	l := &c.Ladder
	if err := readYAML(path, l); err != nil {
		return err
	}
	if l.Win < 1 || l.Loss < 1 || l.Series < 1 || l.Series > 5 || l.Grace < 0 || l.Decay < 1 || len(l.Divisions) != 6 || l.Divisions[0].Min != 0 {
		return fmt.Errorf("ladder.yaml: invalid rules")
	}
	for i, d := range l.Divisions {
		if d.Name == "" || d.Gold <= 0 || i > 0 && d.Min <= l.Divisions[i-1].Min {
			return fmt.Errorf("ladder.yaml: invalid division %d", i)
		}
	}
	return nil
}
func ladderSeason(now time.Time) string { return now.In(shanghai).Format("2006-01") }
func (l LadderConfig) division(score int) int {
	for i := len(l.Divisions) - 1; i > 0; i-- {
		if score >= l.Divisions[i].Min {
			return i
		}
	}
	return 0
}
func (l LadderConfig) reward(peak int) (string, int) {
	d := l.Divisions[l.division(peak)]
	return d.Name, d.Gold
}

// Derive inactivity from the last duel, never the last panel open. Only a
// match writes back the projection and restarts the grace period.
func (l LadderConfig) project(p store.LadderProgress, day int) store.LadderProgress {
	if idle := day - p.LastDay - l.Grace; p.LastDay > 0 && idle > 0 {
		p.Score = max(0, p.Score-idle*l.Decay)
		p.Promoting, p.Wins, p.Losses = false, 0, 0
	}
	return p
}
func (l LadderConfig) play(p *store.LadderProgress, day int, win bool) {
	*p = l.project(*p, day)
	p.LastDay = day
	next := l.division(p.Score) + 1
	if p.Promoting && next < len(l.Divisions) {
		if win {
			p.Wins++
		} else {
			p.Losses++
		}
		if p.Wins < l.Series && p.Losses < l.Series {
			return
		}
		if p.Wins >= l.Series {
			p.Score = l.Divisions[next].Min
		} else {
			p.Score = max(0, p.Score-l.Loss)
		}
		p.Promoting, p.Wins, p.Losses = false, 0, 0
	} else if win {
		p.Score += l.Win
		// Reserve the threshold itself for the series-clinching victory.
		if next < len(l.Divisions) && p.Score >= l.Divisions[next].Min {
			p.Score = l.Divisions[next].Min - 1
			p.Promoting = true
		}
	} else {
		p.Score = max(0, p.Score-l.Loss)
	}
	p.Peak = max(p.Peak, p.Score)
}
func (l LadderConfig) state(p store.LadderProgress, now time.Time) *proto.LadderState {
	t := now.In(shanghai)
	p = l.project(p, t.Day())
	return &proto.LadderState{Season: ladderSeason(t), Days: time.Date(t.Year(), t.Month()+1, 0, 0, 0, 0, 0, shanghai).Day() - t.Day() + 1, Score: p.Score, Division: l.division(p.Score), Peak: l.division(p.Peak), Promoting: p.Promoting, Wins: p.Wins, Losses: p.Losses, Series: l.Series, Grace: l.Grace, Decay: l.Decay, Win: l.Win, Loss: l.Loss, Divisions: l.Divisions}
}
