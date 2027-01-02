package game

import (
	"time"

	"mirserver/internal/proto"
)

var circuitDays = [...]struct{ kind, name string }{
	{kindBloodCastle, "血色城堡"}, {kindDevilSquare, "恶魔广场"}, {"party", "组队副本"},
	{kindBloodCastle, "血色城堡"}, {kindDevilSquare, "恶魔广场"}, {"party", "组队副本"}, {kindDevilSquare, "恶魔广场"},
}
var circuitBosses = [...]struct {
	tpl  int
	site string
	gold int
}{
	{13, "仙踪林 40,72", 3000}, {18, "冰风谷 40,72", 6000}, {23, "地下城 70,70", 12000},
}

func circuitIndex(now time.Time) int { return (int(now.In(shanghai).Weekday()) + 6) % 7 }

// Only called from successful settlements, never from the generic event counter.
func (w *World) circuitClear(e *Entity, kind string, now time.Time) {
	if !w.dailyEnabled() || circuitDays[circuitIndex(now)].kind != kind {
		return
	}
	e.resetDaily(now)
	if !e.daily.FeaturedClear {
		e.daily.FeaturedClear = true
		e.dirty = true
		w.sendCircuit(e, now)
	}
}
func (w *World) circuitKill(e *Entity, tpl int, now time.Time) {
	if !w.dailyEnabled() || w.instance {
		return
	}
	e.resetDaily(now)
	i := e.daily.RushKills
	if i >= 0 && i < len(circuitBosses) && circuitBosses[i].tpl == tpl {
		e.daily.RushKills++
		e.dirty = true
		w.sendCircuit(e, now)
	}
}
func (w *World) sendCircuit(e *Entity, now time.Time) {
	w.send(e, proto.CmdS2CDailyState, 0, w.dailyState(e, now))
}
func (w *World) fillCircuit(e *Entity, s *proto.DailyState, now time.Time) {
	d := e.daily
	i := circuitIndex(now)
	c := proto.DailyCircuit{Dungeon: circuitDays[i].name, Tomorrow: circuitDays[(i+1)%7].name, Loot: 1, Clear: d.FeaturedClear, Claimed: d.FeaturedClaim, Week: d.RushWeek, Recover: d.Recover, FreezeUsed: d.FreezeUsed}
	if i == 6 {
		c.Loot = 2
	}
	for j, b := range circuitBosses {
		c.Rush = append(c.Rush, proto.RushStage{Name: w.content.Monsters[b.tpl].Name, Site: b.site, Gold: b.gold, Done: j < d.RushKills, Claimed: d.RushClaims&(1<<j) != 0})
	}
	s.Circuit = c
	if c.Clear && !c.Claimed || d.RushKills > 0 && d.RushClaims != (1<<d.RushKills)-1 {
		s.Claimable = true
	}
}

func circuitSignin(s proto.DailyState) proto.DailyClaim {
	q := proto.DailyClaim{Kind: "signin", ID: s.Day, Date: s.Date}
	if s.Circuit.Recover > 0 {
		q.Kind, q.ID = "recover", s.Circuit.Recover
	}
	return q
}

// The task/chest batch remains available to older clients. The full collection
// additionally bridges a missed day before checking monthly milestones.
func (w *World) stageExtras(e *Entity, s proto.DailyState, now time.Time) (int, string) {
	n := 0
	claim := func(kind string, id int) string {
		r := w.stageDaily(e, proto.DailyClaim{Kind: kind, ID: id, Date: s.Date}, now)
		if !r.OK {
			return r.Msg
		}
		n++
		return ""
	}
	if !s.Signed {
		q := circuitSignin(s)
		if msg := claim(q.Kind, q.ID); msg != "" {
			return 0, msg
		}
	}
	if m := s.MonthSignin; m != nil {
		for _, t := range m.Milestones {
			if !t.Claimed && e.ach.MonthSignin.Days >= t.Days {
				if msg := claim("monthsignin", t.Days); msg != "" {
					return 0, msg
				}
			}
		}
	}
	if s.Circuit.Clear && !s.Circuit.Claimed {
		if msg := claim("featured", 1); msg != "" {
			return 0, msg
		}
	}
	for i, b := range s.Circuit.Rush {
		if b.Done && !b.Claimed {
			if msg := claim("rush", i+1); msg != "" {
				return 0, msg
			}
		}
	}
	return n, ""
}
