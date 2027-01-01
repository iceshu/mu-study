package game

import (
	"encoding/json"
	"fmt"
	"os"
	"slices"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type diceConfig struct {
	Daily, Bonus int
	Wagers       []int
}

func (c *Content) loadDice(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	d := &c.Dice
	if err := readYAML(path, d); err != nil {
		return err
	}
	if d.Daily < 1 || d.Daily > 100 || d.Bonus < 1 || d.Bonus > 100 || len(d.Wagers) != 3 {
		return fmt.Errorf("dice.yaml: invalid daily, bonus or wager count")
	}
	last := 0
	for _, v := range d.Wagers {
		if v <= last || v > 10000 || v*d.Bonus < 100 {
			return fmt.Errorf("dice.yaml: invalid wager %d", v)
		}
		last = v
	}
	return nil
}

type diceRequest struct {
	Action, Day  string
	Round, Wager int
}

func diceProgress(p store.Dice, day string) store.Dice {
	if p.Day != day {
		return store.Dice{Day: day}
	}
	return p
}

func (w *World) playDice(e *Entity, q diceRequest, day string) map[string]any {
	c := w.content.Dice
	p := diceProgress(e.ach.Dice, day)
	out := map[string]any{"day": day, "daily": c.Daily, "wagers": c.Wagers, "bonus": c.Bonus}
	reply := func(msg string) map[string]any {
		out["msg"], out["played"], out["streak"], out["gold"] = msg, p.Played, p.Streak, e.Gold
		n := 0
		for n < len(p.Recent) && p.Recent[n].Round != 0 {
			n++
		}
		out["recent"] = p.Recent[:n]
		return out
	}
	switch {
	case c.Daily == 0:
		return reply("骰子暂未开放")
	case q.Action == "info":
		return reply("")
	case q.Action != "roll" || !slices.Contains(c.Wagers, q.Wager):
		return reply(msgBadPayload)
	case e.Dead || w.instance || w.trades[e.ID] != nil:
		return reply("请先复活、退出副本或结束交易")
	case q.Day != day || q.Round != p.Played+1:
		return reply("局次已更新，请重新确认")
	case p.Played >= c.Daily:
		return reply("今日次数已用完")
	case e.Gold < q.Wager:
		return reply("金币不足")
	}
	gain := q.Wager
	if p.Streak > 0 {
		gain += q.Wager * c.Bonus / 100
	}
	// Reject before rolling so a full purse cannot selectively cancel wins.
	if _, ok := addGold(e.Gold, gain); !ok {
		return reply("金币已达上限")
	}
	next := *e
	next.ach.Dice = p
	next.ach.Dice.Played++
	mine, npc := 1+w.rollIntn(6), 1+w.rollIntn(6)
	delta := 0
	switch {
	case mine > npc:
		delta = gain
		next.ach.Dice.Streak++
	case mine < npc:
		delta = -q.Wager
		next.ach.Dice.Streak = 0
	}
	next.Gold += delta
	d := &next.ach.Dice
	copy(d.Recent[1:], d.Recent[:])
	d.Recent[0] = store.DiceRound{Round: d.Played, Mine: mine, NPC: npc, Wager: q.Wager, Delta: delta}
	if err := w.persistDice(&next, day, mine > npc); err != nil {
		return reply("保存失败，请重试")
	}
	*e = next
	p = e.ach.Dice
	out["mine"], out["npc"], out["delta"] = mine, npc, delta
	return reply("")
}

func (w *World) onDice(s *net.Session, f proto.Frame) {
	var q diceRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		q = diceRequest{}
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil || w.content == nil {
			return
		}
		now := time.Now()
		if q.Action == "season" {
			board := w.countSeasonBoard(store.DiceSeason, w.content.DiceSeason, e.AccountID, now)
			w.send(e, proto.CmdS2CDice, f.Seq, map[string]any{"season": board})
			return
		}
		out := w.playDice(e, q, dailyDate(now))
		w.send(e, proto.CmdS2CDice, f.Seq, out)
		if _, rolled := out["delta"]; rolled {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
	})
}
