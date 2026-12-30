package game

import (
	"encoding/json"
	"fmt"
	"os"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

type SweepConfig struct{ Percent, Cap, Fee, MaxScore int }

func (c *Content) loadSweep(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	s := &c.Sweep
	if err := readYAML(path, s); err != nil {
		return err
	}
	if s.Percent < 1 || s.Percent >= 100 || s.Cap < 1 || s.Cap > 20 || s.Fee < 1 || s.Fee > 1000000 || s.MaxScore < 1 || s.MaxScore > 10000 {
		return fmt.Errorf("sweep.yaml: invalid economy")
	}
	return nil
}

type sweepRequest struct {
	Action, Kind string
	Fee, ID      int
}
type sweepRow struct {
	Kind    string `json:"kind"`
	Name    string `json:"name"`
	Clear   bool   `json:"clear"`
	Left    int    `json:"left"`
	Fee     int    `json:"fee"`
	Gold    int    `json:"gold"`
	Exp     int    `json:"exp"`
	Percent int    `json:"percent"`
}

// A quote and its settlement always use the same personal clear and price rules.
func (w *World) sweepRows(e *Entity, now time.Time) []sweepRow {
	c, d, t := w.content.Sweep, w.content.Dungeon, w.content.Tower
	score := min(c.MaxScore, e.ach.SquareBest)
	rows := []sweepRow{
		{Kind: kindBloodCastle, Name: "血色城堡", Clear: e.ach.CastleWon, Gold: bcWinGold, Exp: bcWinExp},
		{Kind: kindDevilSquare, Name: "恶魔广场", Clear: score > 0, Gold: score * dsGoldPer, Exp: score * dsExpPerScore},
		{Kind: "party", Name: "组队副本", Clear: e.ach.Clears > 0 && len(d.Waves) > 0, Gold: d.Gold, Exp: d.Exp},
	}
	for i := range rows {
		r := &rows[i]
		r.Percent, r.Fee, r.Left = c.Percent, c.Fee, c.Cap
		if e.ach.SweepDay == dailyDate(now) {
			r.Left = max(0, c.Cap-e.ach.SweepUsed[i])
		}
		r.Exp, r.Gold = r.Exp*c.Percent/100, r.Gold*c.Percent/100
	}
	if c.Cap == 0 {
		rows = rows[:0]
	}
	if len(t.Bands) > 0 {
		n := min(towerTop, e.tower.Best)
		gold, exp := t.sweepYield(n)
		left := 1
		if e.tower.Day == dailyDate(now) && e.tower.Swept {
			left = 0
		}
		rows = append(rows, sweepRow{Kind: "tower", Name: "万魔塔", Clear: n > 0, Left: left, Percent: t.Sweep, Gold: gold, Exp: exp})
	}
	return rows
}

func (w *World) runSweep(e *Entity, q sweepRequest, now time.Time) string {
	if e.Dead || w.instance || w.trades[e.ID] != nil {
		return "请先复活、退出副本或结束交易"
	}
	if q.Kind == "tower" {
		msg, _ := w.towerAction(e, proto.TowerRequest{Action: "sweep"})
		return msg
	}
	for i, r := range w.sweepRows(e, now) {
		if r.Kind != q.Kind {
			continue
		}
		if !r.Clear {
			return "尚未通关"
		}
		if r.Left <= 0 {
			return "今日次数已用完"
		}
		if q.Fee != r.Fee {
			return "费用已更新，请确认"
		}
		if e.Gold < r.Fee {
			return "金币不足"
		}
		next := *e
		if next.ach.SweepDay != dailyDate(now) {
			next.ach.SweepDay = dailyDate(now)
			next.ach.SweepUsed = [3]int{}
		}
		next.ach.SweepUsed[i]++
		balance, ok := addGold(next.Gold-r.Fee, r.Gold)
		if !ok {
			return "金币已达上限"
		}
		next.Gold = balance
		next.ach.Earned += r.Gold
		leveled := w.applyExp(&next, r.Exp)
		if err := w.persistBag(&next); err != nil {
			return "保存失败，请重试"
		}
		*e = next
		w.sendExpGain(e, leveled)
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		return fmt.Sprintf("%s · 消耗 %d 金币 · 金币 +%d · 经验 +%d", r.Name, r.Fee, r.Gold, r.Exp)
	}
	return msgBadPayload
}

// One world queue entry, one staged player document and one durable write.
func (w *World) claimReady(e *Entity, now time.Time) (bool, string) {
	if e.Dead || w.trades[e.ID] != nil {
		return false, "请复活或结束交易后再领取"
	}
	next := *e
	// Expired elite mail is a separate transaction. Let syncPass settle
	// that before retrying rather than publish mail from a staged copy.
	if w.passEnabled() && next.pass.Season != passSeason(now) && (next.pass.Elite || !w.rollPass(&next, now)) {
		return false, "赛季暂不可用"
	}
	count, exp := 0, 0
	if off := next.pendingOffline; off.Minutes > 0 {
		if !w.stageOffline(&next) {
			return false, "金币已达上限"
		}
		exp += off.Exp
		count++
	}
	if w.dailyEnabled() {
		s := w.dailyState(&next, now)
		claim := func(kind string, id int) string {
			res := w.stageDaily(&next, proto.DailyClaim{Kind: kind, ID: id, Date: s.Date}, now)
			if !res.OK {
				return res.Msg
			}
			count++
			return ""
		}
		if !s.Signed {
			if msg := claim("signin", s.Day); msg != "" {
				return false, msg
			}
		}
		for _, t := range s.Tasks {
			if !t.Claimed && t.Count >= t.Target {
				if msg := claim("task", t.ID); msg != "" {
					return false, msg
				}
				exp += t.Exp
			}
		}
		for _, ch := range s.Chests {
			if !ch.Claimed && next.daily.Points >= ch.Points {
				if msg := claim("chest", ch.Points); msg != "" {
					return false, msg
				}
			}
		}
	}
	if w.passEnabled() {
		n, msg := w.stagePass(&next, passRequest{Action: "all"})
		if msg != "" {
			return false, msg
		}
		count += n
	}
	if w.sevenEnabled() {
		w.observeSeven(&next)
		// Goals unlock day bonuses which in turn unlock the finale.
		for ready := w.sevenProgress(&next, now).Ready; ready != 0; ready = w.sevenProgress(&next, now).Ready {
			for id := 1; id <= 36; id++ {
				if ready&sevenBit(id) != 0 {
					if msg := w.stageSeven(&next, id); msg != "" {
						return false, msg
					}
					count++
				}
			}
		}
	}
	if count == 0 {
		return false, "暂无可领取奖励"
	}
	if err := w.persistBag(&next); err != nil {
		return false, "保存失败，请重试"
	}
	gold, leveled := next.Gold-e.Gold, next.Level > e.Level
	items := 0
	for i, it := range next.Inv {
		items += it.Count - e.Inv[i].Count
	}
	var titles []int
	for _, id := range []int{passTitle, sevenTitle} {
		if (next.ach.Unlocked&^e.ach.Unlocked)&(Achievement{ID: id}).bit() != 0 {
			titles = append(titles, id)
		}
	}
	*e = next
	if !leveled {
		w.reportMentor(e)
	}
	if exp > 0 {
		w.sendExpGain(e, leveled)
	}
	if len(titles) > 0 {
		w.sendAchievements(e, 0, titles, "")
	}
	w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
	return true, fmt.Sprintf("已领取 %d 项 · 金币 +%d · 经验 +%d · 物品 +%d", count, gold, exp, items)
}

func (w *World) onSweep(s *net.Session, f proto.Frame) {
	var q sweepRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		q = sweepRequest{}
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil || w.content == nil {
			return
		}
		now := time.Now()
		msg := ""
		claimed := false
		switch q.Action {
		case "info":
		case "first":
			msg = w.claimFirst(e, q.ID)
		case "sweep":
			msg = w.runSweep(e, q, now)
			if q.Kind == "tower" {
				w.sendTower(e, 0, "")
			}
		case "claim":
			claimed, msg = w.claimReady(e, now)
		default:
			msg = msgBadPayload
		}
		if q.Action == "claim" || q.Action == "info" {
			w.sendDaily(e)
			w.syncSeven(e, now, true, 0, "")
			if w.passEnabled() {
				w.syncPass(e, now, true, 0, "")
			}
		}
		w.send(e, proto.CmdS2CSweep, f.Seq, map[string]any{"rows": w.sweepRows(e, now), "first": w.firstRows(e), "best": e.tower.Best, "msg": msg, "claimed": claimed})
	})
}
