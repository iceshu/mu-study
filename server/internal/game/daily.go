package game

import (
	"encoding/json"
	"fmt"
	"os"
	"time"
	_ "time/tzdata"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

// Persisted slots: never renumber when reordering the YAML.
var dailySlots = map[string]int{"kill": 0, "event": 1, "enhance": 2, "recycle": 3, "guild": 4}
var shanghai = func() *time.Location {
	loc, err := time.LoadLocation("Asia/Shanghai")
	if err != nil {
		panic(err)
	}
	return loc
}()

type DailyConfig struct {
	Tasks []struct {
		Kind, Name                string
		Target, Points, Gold, Exp int
	}
	Chests []struct{ Points, Gold, Chance int }
	Signin []int
}

func (c *Content) loadDaily(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	} // legacy content packs
	d := &c.Daily
	if err := readYAML(path, d); err != nil {
		return err
	}
	seen := map[string]bool{}
	total := 0
	for _, t := range d.Tasks {
		if _, ok := dailySlots[t.Kind]; !ok || seen[t.Kind] || t.Name == "" || t.Target < 1 || t.Points < 1 || t.Gold < 1 || t.Exp < 1 {
			return fmt.Errorf("daily.yaml: invalid task %q", t.Kind)
		}
		seen[t.Kind] = true
		total += t.Points
	}
	if total < 100 || len(d.Chests) != 3 || len(d.Signin) != 7 || c.Items[tplBless].Name == "" {
		return fmt.Errorf("daily.yaml: incomplete rewards or insufficient points")
	}
	for i, ch := range d.Chests {
		if ch.Points != [3]int{30, 60, 100}[i] || ch.Gold < 1 || ch.Chance < 0 || ch.Chance > 100 {
			return fmt.Errorf("daily.yaml: invalid chest %d", i)
		}
	}
	for _, gold := range d.Signin {
		if gold < 1 {
			return fmt.Errorf("daily.yaml: invalid sign-in gold")
		}
	}
	return nil
}

func (w *World) dailyEnabled() bool { return w.content != nil && len(w.content.Daily.Signin) == 7 }

func dailyDate(now time.Time) string { return now.In(shanghai).Format(time.DateOnly) }

func (e *Entity) resetDaily(now time.Time) bool {
	date := dailyDate(now)
	if e.daily.Date == date {
		if e.daily.RushWeek == "" { // existing pre-circuit save from today
			e.daily.RushWeek = dailyDate(hallMonday(now))
		}
		return false
	}
	old := e.daily
	week := dailyDate(hallMonday(now))
	e.daily = store.DailyProgress{Date: date, RushWeek: week}
	if old.RushWeek == week {
		e.daily.RushKills = old.RushKills
		e.daily.RushClaims = old.RushClaims
		e.daily.FreezeUsed = old.FreezeUsed
	}
	if !e.daily.FreezeUsed && old.LastSign == dailyDate(now.In(shanghai).AddDate(0, 0, -2)) && old.Streak > 0 && old.Streak < 7 {
		e.daily.Recover = old.Streak + 1
	}
	if old.LastSign == dailyDate(now.In(shanghai).AddDate(0, 0, -1)) && old.Streak > 0 && old.Streak < 7 {
		e.daily.Streak = old.Streak
		e.daily.LastSign = old.LastSign
	}
	return true
}

// Push midnight changes to idle clients too.
func (w *World) tickDaily(now time.Time) {
	if !w.dailyEnabled() && !w.chainEnabled() {
		return
	}
	date := dailyDate(now)
	if date == w.dailyDate {
		return
	}
	w.dailyDate = date
	for _, e := range w.entities {
		if e.Kind == "player" && e.ach.Journal.Day != "" && e.ach.Journal.Day != date {
			resetJournal(&e.ach.Journal, now)
			w.send(e, proto.CmdS2CJournal, 0, w.journalState(e.ach.Journal, "每日委托已更新"))
		}
		if e.Kind == "player" && w.content.Bounty.Limit > 0 && e.bounty.Date != "" && e.bounty.Date != date {
			w.content.Bounty.rotate(&e.bounty, now)
			w.send(e, proto.CmdS2CBounty, 0, w.content.Bounty.state(e.bounty, "今日悬赏已更新"))
		}
		if e.Kind == "player" && w.chainEnabled() && e.chain.Date != "" && e.chain.Date != date {
			e.resetChain(date)
			w.send(e, proto.CmdS2CChain, 0, w.chainState(e, "每日任务链已刷新"))
		}
		if e.Kind == "player" && w.dailyEnabled() && (e.daily.Date != date || (len(w.content.Festival.Gold) > 0 && e.ach.Festival.Date != date)) {
			w.send(e, proto.CmdS2CDailyState, 0, w.dailyState(e, now))
		}
	}
}

func (w *World) advanceDaily(e *Entity, kind string) bool {
	if !w.dailyEnabled() || e == nil || e.Kind != "player" {
		return false
	}
	changed := e.resetDaily(time.Now())
	for _, t := range w.content.Daily.Tasks {
		if t.Kind != kind {
			continue
		}
		i := dailySlots[kind]
		if e.daily.Counts[i] < t.Target {
			e.daily.Counts[i]++
			e.dirty = true
			return true
		}
	}
	return changed
}

func (w *World) dailyAction(e *Entity, kind string) {
	if w.advanceChain(e, kind, time.Now()) {
		w.send(e, proto.CmdS2CChain, 0, w.chainState(e, ""))
	}
	if w.advanceDaily(e, kind) {
		w.sendDaily(e)
	}
}

func (w *World) dailyState(e *Entity, now time.Time) proto.DailyState {
	e.resetDaily(now)
	d := e.daily
	cfg := w.content.Daily
	s := proto.DailyState{Date: d.Date, Points: d.Points, Day: d.Streak, Signed: d.LastSign == d.Date, Signin: cfg.Signin}
	h, m, sec := now.In(shanghai).Clock()
	s.ResetIn = 86400 - (h*3600 + m*60 + sec)
	w.fillWeeklyAct(e, now, &s)
	w.fillMonthSignin(e, &s)
	w.fillFestival(e, now, &s)
	w.fillCircuit(e, &s, now)
	if !s.Signed {
		s.Day++
		s.Claimable = true
	}
	for _, t := range cfg.Tasks {
		i := dailySlots[t.Kind]
		row := proto.DailyTask{ID: i + 1, Name: t.Name, Count: d.Counts[i], Target: t.Target, Points: t.Points, Gold: t.Gold, Exp: t.Exp, Claimed: d.Claimed[i]}
		s.Tasks = append(s.Tasks, row)
		if !row.Claimed && row.Count >= row.Target {
			s.Claimable = true
		}
	}
	for i, ch := range cfg.Chests {
		s.Chests = append(s.Chests, proto.DailyChest{Points: ch.Points, Gold: ch.Gold, Chance: ch.Chance, Claimed: d.Chests[i]})
		if !d.Chests[i] && d.Points >= ch.Points {
			s.Claimable = true
		}
	}
	return s
}

func (w *World) sendDaily(e *Entity) {
	if w.dailyEnabled() && e != nil {
		w.send(e, proto.CmdS2CDailyState, 0, w.dailyState(e, time.Now()))
	}
}

func (w *World) onDailyClaim(sess *net.Session, f proto.Frame) {
	var req proto.DailyClaim
	if json.Unmarshal(f.Payload, &req) != nil {
		_ = sess.Send(proto.CmdS2CDailyResult, f.Seq, proto.DailyResult{Msg: msgBadPayload})
		return
	}
	w.post(func(w *World) {
		e := w.playerBySession(sess.ID())
		res := w.claimDaily(e, req, time.Now())
		_ = sess.Send(proto.CmdS2CDailyResult, f.Seq, res)
		w.sendDaily(e)
		if res.OK {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
	})
}

func (w *World) claimDaily(e *Entity, req proto.DailyClaim, now time.Time) proto.DailyResult {
	if e == nil || e.Kind != "player" || !w.dailyEnabled() {
		return proto.DailyResult{Msg: msgNotInGame}
	}
	if e.Dead || w.trades[e.ID] != nil {
		return proto.DailyResult{Msg: "请复活或结束交易后再领取"}
	}
	if req.Kind == "weeklyact" {
		return w.claimWeeklyAct(e, req, now)
	}
	next := *e
	res := w.stageDaily(&next, req, now)
	if !res.OK {
		return res
	}
	if err := w.persistBag(&next); err != nil {
		return proto.DailyResult{Msg: "保存失败，请重试"}
	}
	leveled, gained := next.Level != e.Level, next.Exp != e.Exp
	*e = next
	if !leveled {
		w.reportMentor(e)
	}
	if leveled || gained {
		w.sendExpGain(e, leveled)
	}
	return res
}

// stageDailyTasks shares the sweep's task-first ordering. Newly unlocked
// chests belong to the same transaction; callers discard next on failure.
func (w *World) stageDailyTasks(next *Entity, s proto.DailyState, now time.Time) (count, exp int, msg string) {
	claim := func(kind string, id int) string {
		res := w.stageDaily(next, proto.DailyClaim{Kind: kind, ID: id, Date: s.Date}, now)
		if !res.OK {
			return res.Msg
		}
		count++
		return ""
	}
	for _, t := range s.Tasks {
		if !t.Claimed && t.Count >= t.Target {
			if msg = claim("task", t.ID); msg != "" {
				return
			}
			exp += t.Exp
		}
	}
	for _, ch := range s.Chests {
		if !ch.Claimed && next.daily.Points >= ch.Points {
			if msg = claim("chest", ch.Points); msg != "" {
				return
			}
		}
	}
	return
}

// Only mutate a disposable player copy. The caller owns persistence and publication.
func (w *World) stageDaily(e *Entity, req proto.DailyClaim, now time.Time) proto.DailyResult {
	s := w.dailyState(e, now)
	if req.Date != s.Date {
		return proto.DailyResult{Msg: "日常已刷新"}
	}
	next := *e
	d := &next.daily
	gold, exp, chance := 0, 0, 0
	switch req.Kind {
	case "all", "collect":
		if w.passEnabled() && next.pass.Elite && next.pass.Season != passSeason(now) {
			return proto.DailyResult{Msg: "赛季暂不可用"}
		}
		n, xp, msg := w.stageDailyTasks(&next, s, now)
		if msg != "" {
			return proto.DailyResult{Msg: msg}
		}
		if req.Kind == "collect" {
			extra, errMsg := w.stageExtras(&next, s, now)
			if errMsg != "" {
				return proto.DailyResult{Msg: errMsg}
			}
			n += extra
		}
		if n == 0 {
			return proto.DailyResult{Msg: "暂无可领取奖励"}
		}
		gold = next.Gold - e.Gold
		*e = next
		return proto.DailyResult{OK: true, Msg: fmt.Sprintf("日常领取 %d 项 · 金币 +%d · 经验 +%d", n, gold, xp)}
	case "task":
		for _, t := range s.Tasks {
			if req.ID == t.ID && !t.Claimed && t.Count >= t.Target {
				d.Claimed[t.ID-1] = true
				d.Points += t.Points
				if s.WeeklyAct != nil {
					next.ach.WeeklyAct.Points += t.Points
				}
				w.gainPass(&next, now, "daily", t.Points)
				gold, exp = t.Gold, t.Exp
				break
			}
		}
	case "chest":
		for i, ch := range s.Chests {
			if req.ID == ch.Points && !ch.Claimed && s.Points >= ch.Points {
				d.Chests[i] = true
				gold, chance = ch.Gold, ch.Chance
				break
			}
		}
	case "festival", "login":
		return w.stageFestival(e, s.Festival, req)
	case "monthsignin":
		if m := s.MonthSignin; m != nil {
			for i, tier := range m.Milestones {
				if req.ID == tier.Days && m.Days >= tier.Days && !tier.Claimed {
					next.ach.MonthSignin.Claimed[i] = true
					gold = tier.Gold
					break
				}
			}
		}
	case "featured":
		if req.ID != 1 || !d.FeaturedClear || d.FeaturedClaim {
			return proto.DailyResult{Msg: "未通关或已领取"}
		}
		if !w.addItem(&next, Item{TplID: tplBless, Count: s.Circuit.Loot}) {
			return proto.DailyResult{Msg: msgBagFull}
		}
		d.FeaturedClaim = true
		*e = next
		return proto.DailyResult{OK: true, Msg: fmt.Sprintf("祝福宝石 +%d", s.Circuit.Loot)}
	case "rush":
		if req.ID > 0 && req.ID <= len(s.Circuit.Rush) {
			b := s.Circuit.Rush[req.ID-1]
			if b.Done && !b.Claimed {
				d.RushClaims |= 1 << (req.ID - 1)
				gold = b.Gold
			}
		}
	case "recover", "signin":
		if req.Kind == "recover" {
			if d.Recover == 0 || req.ID != d.Recover {
				return proto.DailyResult{Msg: "无可用续签"}
			}
			s.Day = d.Recover
			d.FreezeUsed = true
		}
		if !s.Signed && req.ID == s.Day {
			d.Recover = 0
			if s.MonthSignin != nil {
				next.ach.MonthSignin.Days++
			}
			next.ach.Signs++
			d.LastSign = s.Date
			d.Streak = s.Day
			gold = s.Signin[s.Day-1]
		}
	}
	if gold == 0 {
		return proto.DailyResult{Msg: "未达成或已领取"}
	}
	balance, ok := addGold(next.Gold, gold)
	if !ok {
		return proto.DailyResult{Msg: "金币已达上限"}
	}
	next.Gold = balance
	next.ach.Earned += gold
	msg := fmt.Sprintf("金币 +%d", gold)
	if req.Kind == "task" && req.ID == dailySlots["kill"]+1 && w.content.Treasure.Cap > 0 {
		if !w.addItem(&next, Item{TplID: tplTreasure, Count: 1}) {
			return proto.DailyResult{Msg: msgBagFull}
		}
		msg += " · 藏宝图 +1"
	}
	if chance > 0 {
		// Check space before rolling so a full bag never changes the odds.
		if !w.fitsIn(bagItems(&next), tplBless, 1) {
			return proto.DailyResult{Msg: "请先为祝福宝石腾出空间"}
		}
		if w.rollIntn(100) < chance {
			if !w.addItem(&next, Item{TplID: tplBless, Count: 1}) {
				return proto.DailyResult{Msg: msgBagFull}
			}
			msg += " · 祝福宝石 +1"
		}
	}
	if exp > 0 {
		w.applyExp(&next, exp)
		msg += fmt.Sprintf(" · 经验 +%d", exp)
	}
	*e = next
	return proto.DailyResult{OK: true, Msg: msg}
}
