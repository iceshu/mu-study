package game

import (
	"encoding/json"
	"fmt"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type WheelPrize struct {
	Gold    int  `json:"gold"`
	Exp     int  `json:"exp"`
	Weight  int  `json:"weight"`
	Jackpot bool `json:"jackpot"`
}

type WheelRules struct {
	Fee    int          `json:"fee"`
	Limit  int          `json:"limit"`
	Pity   int          `json:"pity"`
	Prizes []WheelPrize `json:"prizes"`
	total  int
}

func (c *Content) loadWheel(path string) error {
	var r WheelRules
	if err := readYAML(path, &r); err != nil {
		return err
	}
	if r.Fee < 1 || r.Fee > 999999 || r.Limit < 2 || r.Limit > 100 || r.Pity < 2 || r.Pity > 999 || len(r.Prizes) != 8 {
		return fmt.Errorf("wheel.yaml: invalid rules")
	}
	jackpots := 0
	for i, p := range r.Prizes {
		if p.Weight < 1 || p.Weight > 1000000 || p.Gold < 0 || p.Gold > 999999 || p.Exp < 0 || p.Exp > 999999 || (p.Gold > 0) == (p.Exp > 0) {
			return fmt.Errorf("wheel.yaml: invalid sector %d", i)
		}
		if p.Jackpot {
			jackpots++
		}
		r.total += p.Weight
	}
	if jackpots != 1 {
		return fmt.Errorf("wheel.yaml: expected one jackpot")
	}
	c.Wheel = r
	return nil
}

func (r WheelRules) pick(ticket, misses int) int {
	for i, p := range r.Prizes {
		if misses+1 >= r.Pity {
			if p.Jackpot {
				return i
			}
		} else {
			ticket -= p.Weight
			if ticket < 0 {
				return i
			}
		}
	}
	panic("wheel: ticket outside validated prize pool")
}

func wheelUsed(e *Entity, day string) int {
	if e.ach.WheelDay != day {
		return 0
	}
	return e.ach.WheelSpins
}

func (w *World) spinWheel(e *Entity, now time.Time, q proto.WheelRequest) (int, string) {
	day := dailyDate(now)
	if e.Dead || w.instance || w.trades[e.ID] != nil {
		return -1, "请先复活、退出副本或结束交易"
	}
	r := w.content.Wheel
	used := wheelUsed(e, day)
	if used >= r.Limit {
		return -1, "今日次数已用完"
	}
	fee := r.Fee
	if used == 0 {
		fee = 0
	}
	if q.Fee != fee || q.Used != used {
		return -1, "次数或费用已更新，请确认后再转"
	}
	if e.Gold < fee {
		return -1, "金币不足"
	}
	i := r.pick(w.rollIntn(r.total), e.ach.WheelMisses)
	p := r.Prizes[i]
	gold, ok := addGold(e.Gold-fee, p.Gold)
	if !ok {
		return -1, "金币已达上限"
	}
	next := *e
	next.Gold = gold
	next.ach.Earned += p.Gold
	next.ach.WheelDay = day
	next.ach.WheelSpins = used + 1
	history := next.ach.WheelHistory[:]
	copy(history[1:], history)
	history[0] = store.WheelResult{Day: day, Spin: used + 1, Fee: fee, Gold: p.Gold, Exp: p.Exp, Jackpot: p.Jackpot, Pity: e.ach.WheelMisses+1 >= r.Pity}
	next.ach.WheelMisses++
	if p.Jackpot {
		next.ach.WheelMisses = 0
	}
	leveled := p.Exp > 0 && w.applyExp(&next, p.Exp)
	if err := w.persistCountSeason(&next, now, store.WheelSeason, w.content.WheelSeason); err != nil {
		return -1, "保存失败，请重试"
	}
	*e = next
	if p.Exp > 0 {
		w.sendExpGain(e, leveled)
	}
	w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	return i, ""
}

func (w *World) onWheel(s *net.Session, f proto.Frame) {
	var q proto.WheelRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		q = proto.WheelRequest{}
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil || w.content == nil {
			return
		}
		now := time.Now()
		winner, msg := -1, ""
		switch q.Action {
		case "info":
		case "season":
			board := w.countSeasonBoard(store.WheelSeason, w.content.WheelSeason, e.AccountID, now)
			w.send(e, proto.CmdS2CWheel, f.Seq, map[string]any{"season": board})
			return
		case "spin":
			winner, msg = w.spinWheel(e, now, q)
		default:
			msg = msgBadPayload
		}
		history := e.ach.WheelHistory[:]
		for len(history) > 0 && history[len(history)-1].Spin == 0 {
			history = history[:len(history)-1]
		}
		w.send(e, proto.CmdS2CWheel, f.Seq, map[string]any{
			"rules": w.content.Wheel, "used": wheelUsed(e, dailyDate(now)), "gold": e.Gold,
			"misses": e.ach.WheelMisses, "winner": winner, "msg": msg, "history": history,
		})
	})
}
