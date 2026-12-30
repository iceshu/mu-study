package game

import (
	"encoding/json"
	"fmt"
	"math/rand"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type BlackMarketConfig struct {
	Pool, Tenths []int
	Stock        int
}

func (c *Content) loadBlackMarket(path string) error {
	var b BlackMarketConfig
	if err := readYAML(path, &b); err != nil {
		return err
	}
	if len(b.Pool) < 3 || len(b.Tenths) == 0 || b.Stock < 1 || b.Stock > 99 {
		return fmt.Errorf("%s: invalid pool, discounts or stock", path)
	}
	seen := map[int]bool{}
	for _, id := range b.Pool {
		item, ok := c.Items[id]
		if !ok || !stacks(item) || seen[id] || item.Price < 10 || item.Price > 100000000 || item.Price%10 != 0 {
			return fmt.Errorf("%s: invalid item %d", path, id)
		}
		seen[id] = true
	}
	for _, d := range b.Tenths {
		if d < 6 || d > 9 {
			return fmt.Errorf("%s: invalid price fraction %d/10", path, d)
		}
	}
	c.BlackMarket = b
	return nil
}

type blackOffer struct {
	ID     int    `json:"id"`
	Name   string `json:"name"`
	Base   int    `json:"base"`
	Tenths int    `json:"tenths"`
	Price  int    `json:"price"`
	Stock  int    `json:"stock"`
	Bought int    `json:"bought"`
}
type blackRequest struct {
	Action                 string
	Day, ID, Price, Bought int
}

// The same rotation on every map and after restart; only personal stock is saved.
func (c *Content) blackOffers(p store.BlackMarketProgress) [3]blackOffer {
	b := c.BlackMarket
	rng := rand.New(rand.NewSource(int64(p.Day)))
	order := rng.Perm(len(b.Pool))
	var offers [3]blackOffer
	for i := range offers {
		id := b.Pool[order[i]]
		item := c.Items[id]
		d := b.Tenths[rng.Intn(len(b.Tenths))]
		offers[i] = blackOffer{id, item.Name, item.Price, d, item.Price / 10 * d, b.Stock, p.Bought[i]}
	}
	return offers
}

func (w *World) blackMarket(e *Entity, q blackRequest, now time.Time) map[string]any {
	y, m, d := now.In(shanghai).Date()
	day := y*10000 + int(m)*100 + d
	if e.blackMarket.Day != day {
		e.blackMarket = store.BlackMarketProgress{Day: day}
	}
	offers := w.content.blackOffers(e.blackMarket)
	msg := ""
	if q.Action != "info" {
		msg = msgBadPayload
		if q.Action == "buy" {
			for i, o := range offers {
				if o.ID != q.ID {
					continue
				}
				msg = w.buyBlackOffer(e, q, i, o)
				offers[i].Bought = e.blackMarket.Bought[i]
				break
			}
			if q.Day != day {
				msg = "今日已换货，请重新选择"
			}
		}
	}
	return map[string]any{"day": day, "gold": e.Gold, "offers": offers, "msg": msg}
}

func (w *World) buyBlackOffer(e *Entity, q blackRequest, i int, o blackOffer) string {
	if q.Day != e.blackMarket.Day || q.Price != o.Price || q.Bought != o.Bought {
		return "报价或库存已更新"
	}
	if o.Bought >= o.Stock {
		return "今日已售罄"
	}
	if e.Dead || w.trades[e.ID] != nil {
		return "死亡或交易中无法购买"
	}
	if e.Gold < o.Price {
		return "金币不足"
	}
	next := *e
	if !w.addItem(&next, Item{TplID: o.ID, Count: 1}) {
		return "背包空间不足"
	}
	next.Gold -= o.Price
	next.blackMarket.Bought[i]++
	if w.persistBag(&next) != nil {
		return "保存失败，请重试"
	}
	*e = next
	w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	return "已购入 · " + o.Name + " × 1"
}

func (w *World) onBlackMarket(s *net.Session, f proto.Frame) {
	var q blackRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil || w.content == nil || len(w.content.BlackMarket.Pool) < 3 {
			return
		}
		w.send(e, proto.CmdS2CBlackMarket, f.Seq, w.blackMarket(e, q, time.Now()))
	})
}
