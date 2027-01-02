package game

import (
	"encoding/json"
	"fmt"
	"os"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

const daySeconds = 86400
const (
	guideKill = iota
	guideWear
	guideLearn
	guideGuild
	guideMarket
	guideTower
	guideCount
)

type guideGoal struct {
	Level int    `json:"level"`
	Name  string `json:"name"`
	Gold  int    `json:"gold"`
}
type ComebackConfig struct {
	Offline  int64 `yaml:"offline_days"`
	Cooldown int64 `yaml:"cooldown_days"`
	ExpPct   int   `yaml:"exp_pct"`
	Daily    []int
	Guide    []guideGoal
}

func (c *Content) loadComeback(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	cfg := &c.Comeback
	if err := readYAML(path, cfg); err != nil {
		return err
	}
	if cfg.Offline < 1 || cfg.Offline > 365 || cfg.Cooldown < 7 || cfg.Cooldown > 365 || cfg.ExpPct < 1 || cfg.ExpPct > 200 || len(cfg.Daily) != 7 || len(cfg.Guide) != guideCount {
		return fmt.Errorf("invalid comeback.yaml schedule")
	}
	for _, gold := range cfg.Daily {
		if gold < 1 || gold > 1000000 {
			return fmt.Errorf("invalid comeback gold")
		}
	}
	prev := 0
	for _, g := range cfg.Guide {
		if g.Level <= prev || g.Level > 30 || g.Name == "" || g.Gold < 1 || g.Gold > 1000000 {
			return fmt.Errorf("invalid guide step %v", g)
		}
		prev = g.Level
	}
	return nil
}
func (w *World) journeyEnabled() bool { return w.content != nil && len(w.content.Comeback.Daily) == 7 }
func (w *World) comebackEligible(e *Entity, now time.Time) bool {
	if !w.journeyEnabled() || e.lastSeen <= 0 {
		return false
	}
	c := w.content.Comeback
	return now.Unix()-e.lastSeen >= c.Offline*daySeconds && (e.ach.ComebackStart == 0 || now.Unix()-e.ach.ComebackStart >= c.Cooldown*daySeconds)
}

const comebackDuration = 7 * daySeconds

// The calendar and combat use the same non-renewing return window.
func (w *World) boostRemaining(e *Entity, now time.Time) int64 {
	age := now.Unix() - e.ach.ComebackStart
	if !w.journeyEnabled() || e.ach.ComebackStart <= 0 || age < 0 || age >= comebackDuration {
		return 0
	}
	return comebackDuration - age
}
func (w *World) comebackDay(e *Entity, now time.Time) int {
	if left := w.boostRemaining(e, now); left > 0 {
		return 1 + int((comebackDuration-left)/daySeconds)
	}
	return 0
}
func (e *Entity) markGuide(i int) {
	if e.ach.GuideDone&(1<<i) == 0 {
		e.ach.GuideDone |= 1 << i
		e.dirty = true
	}
}

// Keep evidence even if a player later unequips or rebirths. Level gates
// apply to rewards, not the order in which systems are discovered.
func (e *Entity) observeGuide() {
	if e.ach.Kills > 0 {
		e.markGuide(guideKill)
	}
	// Wear is recorded by tryEquip, not inferred from free starter gear.
	for id, lv := range e.SkillLevel {
		if lv > 0 && !isInnateSkill(id) {
			e.markGuide(guideLearn)
			break
		}
	}
	if e.tower.Best > 0 {
		e.markGuide(guideTower)
	}
}

type journeyProgress struct {
	Start                     int64 `json:"start"`
	Day                       int   `json:"day"`
	ExpPct                    int   `json:"expPct"`
	Level                     int   `json:"level"`
	DailyClaims, Done, Claims uint8 `json:"-"`
}

func (w *World) journey(e *Entity, now time.Time) journeyProgress {
	e.observeGuide()
	p := journeyProgress{Day: w.comebackDay(e, now), Level: e.Level, Done: e.ach.GuideDone, Claims: e.ach.GuideClaims}
	if e.Rebirth > 0 {
		p.Level = max(30, p.Level)
	}
	if p.Day > 0 {
		p.Start = e.ach.ComebackStart
		p.ExpPct = w.content.Comeback.ExpPct
		p.DailyClaims = e.ach.ComebackClaims
	}
	return p
}
func (p journeyProgress) ready(i int, g guideGoal) bool {
	return g.Level <= p.Level && p.Done&(1<<i) != 0 && p.Claims&(1<<i) == 0
}

type journeyRow struct {
	guideGoal
	Claimed bool `json:"claimed"`
	Ready   bool `json:"ready"`
}

func (w *World) syncJourney(e *Entity, now time.Time, force bool, seq uint32, msg string) {
	if !w.journeyEnabled() {
		return
	}
	p := w.journey(e, now)
	if !force && e.journeySent == p {
		return
	}
	e.journeySent = p
	state := struct {
		journeyProgress
		OfflineDays  int64        `json:"offlineDays"`
		CooldownDays int64        `json:"cooldownDays"`
		Daily        []journeyRow `json:"daily"`
		Guide        []journeyRow `json:"guide"`
		Msg          string       `json:"msg"`
	}{journeyProgress: p, Msg: msg, OfflineDays: w.content.Comeback.Offline, CooldownDays: w.content.Comeback.Cooldown}
	for i, gold := range w.content.Comeback.Daily {
		claimed := p.DailyClaims&(1<<i) != 0
		state.Daily = append(state.Daily, journeyRow{guideGoal{Gold: gold}, claimed, !claimed && p.Day == i+1})
	}
	for i, g := range w.content.Comeback.Guide {
		state.Guide = append(state.Guide, journeyRow{g, p.Claims&(1<<i) != 0, p.ready(i, g)})
	}
	w.send(e, proto.CmdS2CJourney, seq, state)
}

type journeyRequest struct {
	Action string
	ID     int
	Start  int64
}

func (w *World) claimJourney(e *Entity, q journeyRequest, now time.Time) string {
	if !w.journeyEnabled() || q.ID < 1 || e.Dead || w.trades[e.ID] != nil {
		return "当前无法领取"
	}
	p := w.journey(e, now)
	next := *e
	i := q.ID - 1
	c := w.content.Comeback
	var gold int
	switch q.Action {
	case "daily":
		if q.Start != p.Start || q.ID != p.Day || p.DailyClaims&(1<<i) != 0 {
			return "不在领取时间或已领取"
		}
		next.ach.ComebackClaims |= 1 << i
		gold = c.Daily[i]
	case "guide":
		if i >= len(c.Guide) || !p.ready(i, c.Guide[i]) {
			return "目标未完成或已领取"
		}
		next.ach.GuideClaims |= 1 << i
		gold = c.Guide[i].Gold
	default:
		return "无效操作"
	}
	balance, ok := addGold(e.Gold, gold)
	if !ok {
		return "金币已达上限"
	}
	next.Gold = balance
	if err := w.persistBag(&next); err != nil {
		return "保存失败，请重试"
	}
	*e = next
	w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	return fmt.Sprintf("已领取 %d 金币", gold)
}
func (w *World) onJourney(s *net.Session, f proto.Frame) {
	var q journeyRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil {
			return
		}
		now := time.Now()
		msg := ""
		if q.Action != "info" {
			msg = w.claimJourney(e, q, now)
		}
		w.syncJourney(e, now, true, f.Seq, msg)
	})
}
