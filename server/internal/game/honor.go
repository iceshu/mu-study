package game

import (
	"encoding/json"
	"fmt"
	"os"
	"time"
	"unicode/utf8"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

type HonorRules struct {
	Arena, War, Siege int
	Ranks             []proto.HonorRank
	Offers            []proto.HonorOffer
}

func (c *Content) loadHonor(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var h HonorRules
	if err := readYAML(path, &h); err != nil {
		return err
	}
	if h.Arena < 1 || h.War < 1 || h.Siege < 1 || len(h.Ranks) < 1 || len(h.Ranks) > 6 || h.Ranks[0].Min != 0 || len(h.Offers) < 1 || len(h.Offers) > 4 {
		return fmt.Errorf("%s: invalid honor rules", path)
	}
	for i, r := range h.Ranks {
		if r.Name == "" || utf8.RuneCountInString(r.Name) > 4 || i > 0 && r.Min <= h.Ranks[i-1].Min {
			return fmt.Errorf("%s: invalid rank %d", path, i)
		}
	}
	seen := map[int]bool{}
	for i, o := range h.Offers {
		item, ok := c.Items[o.ID]
		if o.Tier < 0 || o.Tier >= len(h.Ranks) || o.Count < 0 || o.Count > stackMax || !ok || !stacks(item) || seen[o.ID] || o.Cost < 1 || o.Limit < 1 {
			return fmt.Errorf("%s: invalid offer %d", path, o.ID)
		}
		seen[o.ID] = true
		h.Offers[i].Name = item.Name
	}
	c.Honor = h
	return nil
}

func (e *Entity) gainHonor(n int) {
	if n <= 0 {
		return
	}
	e.honor.Earned += n
	e.honor.Balance += n
	e.dirty = true
}

func (w *World) tryHonor(e *Entity, q proto.HonorReq, now time.Time) proto.HonorState {
	if e == nil || e.Kind != "player" {
		return proto.HonorState{Msg: msgNotInGame}
	}
	h := w.content.Honor
	if len(h.Ranks) == 0 {
		return proto.HonorState{Msg: "荣誉商店未开放"}
	}
	year, week := now.In(shanghai).ISOWeek()
	key := year*100 + week
	bought := e.honor.Bought
	if e.honor.Week != key {
		bought = nil
	}
	v := proto.HonorState{Balance: e.honor.Balance, Earned: e.honor.Earned, Ranks: h.Ranks, Arena: h.Arena, War: h.War, Siege: h.Siege}
	for i, r := range h.Ranks {
		if v.Earned >= r.Min {
			v.Tier = i
		}
	}
	var offer *proto.HonorOffer
	v.Offers = make([]proto.HonorOffer, len(h.Offers))
	for i, o := range h.Offers {
		o.Count = max(1, o.Count)
		o.Left = max(0, o.Limit-bought[o.ID])
		v.Offers[i] = o
		if o.ID == q.ID {
			offer = &v.Offers[i]
		}
	}
	switch {
	case q.Action == "view":
		v.OK = true
	case q.Action != "buy" || offer == nil:
		v.Msg = msgBadPayload
	case e.Dead || w.trades[e.ID] != nil:
		v.Msg = "死亡或交易中无法兑换"
	case v.Tier < offer.Tier:
		v.Msg = "需要军衔：" + h.Ranks[offer.Tier].Name
	case offer.Left == 0:
		v.Msg = "本周已兑完"
	case v.Balance < offer.Cost:
		v.Msg = "荣誉不足"
	default:
		next := *e
		if !w.addItem(&next, Item{TplID: q.ID, Count: offer.Count}) {
			v.Msg = "背包空间不足"
			return v
		}
		next.honor.Bought = copyIntMap(bought)
		if next.honor.Bought == nil {
			next.honor.Bought = map[int]int{}
		}
		next.honor.Week = key
		next.honor.Bought[q.ID]++
		next.honor.Balance -= offer.Cost
		if w.persistBag(&next) != nil {
			v.Msg = "保存失败，请重试"
			return v
		}
		*e = next
		v.OK = true
		v.Msg = fmt.Sprintf("已兑换%s ×%d", offer.Name, offer.Count)
		v.Balance = next.honor.Balance
		offer.Left--
	}
	return v
}

func (w *World) onHonor(s *net.Session, f proto.Frame) {
	var q proto.HonorReq
	if json.Unmarshal(f.Payload, &q) != nil {
		_ = s.Send(proto.CmdS2CHonor, f.Seq, proto.HonorState{Msg: msgBadPayload})
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		v := w.tryHonor(e, q, time.Now())
		_ = s.Send(proto.CmdS2CHonor, f.Seq, v)
		if v.OK && q.Action == "buy" {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
	})
}
