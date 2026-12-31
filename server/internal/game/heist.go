package game

import (
	"encoding/json"
	"fmt"
	"os"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type heistConfig struct {
	Daily        int
	Chance, Loot []int
}

func (c *Content) loadHeist(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var v heistConfig
	if err := readYAML(path, &v); err != nil {
		return err
	}
	if v.Daily < 1 || v.Daily > 100 || len(v.Chance) != 3 || len(v.Loot) != 3 {
		return fmt.Errorf("vault.yaml: expected daily 1-100 and three chances and rewards")
	}
	last := 0
	for i, g := range v.Loot {
		if g <= last || g > 100000 || v.Chance[i] < 1 || v.Chance[i] > 100 {
			return fmt.Errorf("vault.yaml: invalid chance or loot at %d", i)
		}
		last = g
	}
	c.Heist = v
	return nil
}

type heistRequest struct {
	Action, Day  string
	Played, Step int
}

// Step 0 is idle. Active runs survive reconnects but expire at local midnight.
func (w *World) heist(e *Entity, q heistRequest, now time.Time) map[string]any {
	c := w.content.Heist
	day, week := dailyDate(now), hallMonday(now).Format(time.DateOnly)
	p := e.ach.Heist
	if p.Week != week {
		p = store.Heist{Week: week}
	}
	if p.Day != day {
		p.Day, p.Played, p.Step, p.Score = day, 0, 0, 0
	}
	reply := func(msg string) map[string]any {
		return map[string]any{"day": day, "week": week, "daily": c.Daily, "chance": c.Chance, "loot": c.Loot, "played": p.Played, "step": p.Step, "score": p.Score, "best": p.Best, "gold": e.Gold, "msg": msg}
	}
	switch {
	case q.Action == "season":
		return map[string]any{"season": w.countSeasonBoard(store.VaultSeason, w.content.VaultSeason, e.AccountID, now)}
	case c.Daily == 0:
		return reply("金库暂未开放")
	case q.Action == "info":
		return reply("")
	case e.Dead || w.instance || w.trades[e.ID] != nil:
		return reply("请先复活、退出副本或结束交易")
	case q.Day != day || q.Played != p.Played || q.Step != p.Step:
		return reply("进度已更新，请重新确认")
	}
	next := *e
	h := &next.ach.Heist
	*h = p
	msg := ""
	tier, bonus := 0, 0
	switch q.Action {
	case "start":
		if p.Step != 0 {
			return reply("请先完成本次潜入")
		}
		if p.Played >= c.Daily {
			return reply("今日次数已用完")
		}
		h.Played++
		h.Step, h.Score = 1, 0
	case "bypass", "disarm":
		if p.Step < 1 || p.Step > 3 {
			return reply("请先潜入金库")
		}
		// Check the maximum possible payout before rolling; never reroll on overflow.
		if p.Step == 3 {
			maxGain := c.Loot[2] + max(0, c.Loot[2]-p.Best)
			if _, ok := addGold(e.Gold, maxGain); !ok {
				return reply("请先腾出金币空间")
			}
		}
		if q.Action == "bypass" {
			h.Score++
			msg = "绕过机关  +1"
		} else if w.rollIntn(100) < c.Chance[p.Step-1] {
			h.Score += 2
			msg = "拆解成功  +2"
		} else {
			msg = "触发陷阱  +0"
		}
		h.Step++
		if h.Step == 4 {
			h.Step = 0
			tier = 1
			if h.Score >= 4 {
				tier++
			}
			if h.Score == 6 {
				tier++
			}
			gold := c.Loot[tier-1]
			// Best stores gold rather than a tier index to avoid re-paying after retuning.
			bonus = max(0, gold-p.Best)
			h.Best += bonus
			next.Gold += gold + bonus
		}
	default:
		return reply(msgBadPayload)
	}
	var err error
	if tier > 0 {
		err = w.persistCountSeason(&next, now, store.VaultSeason, w.content.VaultSeason)
	} else {
		err = w.persistBag(&next)
	}
	if err != nil {
		return reply("保存失败，请重试")
	}
	*e = next
	p = e.ach.Heist
	out := reply(msg)
	if tier > 0 {
		out["tier"], out["bonus"], out["gain"] = tier, bonus, c.Loot[tier-1]+bonus
	}
	return out
}

func (w *World) onHeist(s *net.Session, f proto.Frame) {
	var q heistRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		q = heistRequest{}
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil || w.content == nil {
			return
		}
		out := w.heist(e, q, time.Now())
		w.send(e, proto.CmdS2CHeist, f.Seq, out)
		if _, paid := out["gain"]; paid {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
	})
}
