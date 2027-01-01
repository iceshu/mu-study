package game

import (
	"context"
	"encoding/json"
	"fmt"
	"hash/fnv"
	"os"
	"slices"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type caravanGood struct {
	ID, Name string
	Prices   map[string]int
}
type caravanConfig struct {
	Capacity int
	Markets  map[string]string
	Goods    []caravanGood
}

func (c *Content) loadCaravan(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var v caravanConfig
	if err := readYAML(path, &v); err != nil {
		return err
	}
	if v.Capacity < 1 || v.Capacity > 99 || len(v.Markets) < 2 || len(v.Goods) < 1 || len(v.Goods) > 3 {
		return fmt.Errorf("caravan.yaml: expected capacity 1..99, at least two markets and 1..3 goods")
	}
	seen := map[string]bool{}
	for _, g := range v.Goods {
		if g.ID == "" || seen[g.ID] || g.Name == "" {
			return fmt.Errorf("caravan.yaml: invalid good %q", g.ID)
		}
		seen[g.ID] = true
		for id, name := range v.Markets {
			if id == "" || name == "" || g.Prices[id] < 10 || g.Prices[id] > 90000 {
				return fmt.Errorf("caravan.yaml: invalid market or price for %s in %s", g.ID, id)
			}
		}
	}
	c.Caravan = v
	return nil
}

// Same quote across worlds and restarts. A 10% spread prevents local arbitrage.
func (g caravanGood) quote(market, day string) (buy, sell int) {
	h := fnv.New32a()
	h.Write([]byte(market + ":" + g.ID + ":" + day))
	buy = g.Prices[market] * (90 + int(h.Sum32()%21)) / 100
	return buy, buy * 9 / 10
}

type caravanRequest struct {
	Action, Map, Day, ID string
	Price, Held          int
}

func cargoUsed(e *Entity) int {
	n := 0
	for _, count := range e.cargo {
		n += count
	}
	return n
}

func (w *World) tradeCargo(e *Entity, q caravanRequest, day string) string {
	c := w.content.Caravan
	if e.Dead || w.instance || w.trades[e.ID] != nil || c.Markets[w.mapID] == "" {
		return "当前无法交易"
	}
	for _, g := range c.Goods {
		if g.ID != q.ID {
			continue
		}
		buy, sell := g.quote(w.mapID, day)
		held := e.cargo[g.ID]
		if q.Map != w.mapID || q.Day != day || q.Held != held || (q.Action == "buy" && q.Price != buy) || (q.Action == "sell" && q.Price != sell) {
			return "行情或货物已变化，请重新确认"
		}
		gold := e.Gold
		var msg string
		switch q.Action {
		case "buy":
			if cargoUsed(e) >= c.Capacity {
				return "货舱已满"
			}
			if gold < buy {
				return "金币不足"
			}
			gold -= buy
			held++
			msg = fmt.Sprintf("购入 %s  ·  金币 −%d", g.Name, buy)
		case "sell":
			if held <= 0 {
				return "货物不足"
			}
			var ok bool
			gold, ok = addGold(gold, sell)
			if !ok {
				return "金币已达上限"
			}
			held--
			msg = fmt.Sprintf("售出 %s  ·  金币 +%d", g.Name, sell)
		default:
			return msgBadPayload
		}
		// Persist both sides in one character snapshot before publishing either.
		next := w.snapshotPlayer(e)
		next.Gold = gold
		if next.Cargo == nil {
			next.Cargo = map[string]int{}
		}
		if held == 0 {
			delete(next.Cargo, g.ID)
		} else {
			next.Cargo[g.ID] = held
		}
		// Legacy cargo has no cost basis and sells before any tracked units.
		costs := next.CargoCosts[g.ID]
		profit := 0
		if q.Action == "buy" {
			if next.CargoCosts == nil {
				next.CargoCosts = make(map[string][]int)
			}
			next.CargoCosts[g.ID] = append(slices.Clone(costs), buy)
		} else if len(costs) == held+1 {
			profit = sell - costs[0]
			if held == 0 {
				delete(next.CargoCosts, g.ID)
			} else {
				next.CargoCosts[g.ID] = costs[1:]
			}
		}
		var err error
		if db, ok := w.players.(*store.SQLiteStore); ok && profit != 0 && len(w.content.CaravanSeason) > 0 {
			err = db.SaveCaravan(next, day[:7], profit)
		} else if w.players != nil {
			err = w.players.SavePlayer(context.Background(), next)
		}
		if err != nil {
			return "保存失败，请重试"
		}
		e.Gold, e.cargo, e.cargoCosts = gold, next.Cargo, next.CargoCosts
		e.dirty = true
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		return msg
	}
	return msgBadPayload
}

func (w *World) caravan(e *Entity, q caravanRequest, day string) map[string]any {
	c := w.content.Caravan
	msg := ""
	rows := make([]map[string]any, 0, len(c.Goods))
	if w.instance || c.Markets[w.mapID] == "" {
		msg = "当前地图没有商队驻点"
	} else {
		if q.Action != "info" {
			msg = w.tradeCargo(e, q, day)
		}
		for _, g := range c.Goods {
			buy, sell := g.quote(w.mapID, day)
			best, dest := 0, ""
			for id := range c.Markets {
				if id == w.mapID {
					continue
				}
				_, price := g.quote(id, day)
				if price > best || (price == best && id < dest) {
					best, dest = price, id
				}
			}
			held := e.cargo[g.ID]
			row := map[string]any{"id": g.ID, "name": g.Name, "held": held, "buy": buy, "sell": sell, "dest": c.Markets[dest], "best": best}
			// As in tradeCargo, legacy units without a cost sell first.
			if costs := e.cargoCosts[g.ID]; held > 0 && len(costs) == held {
				row["nextCost"] = costs[0]
			}
			rows = append(rows, row)
		}
	}
	return map[string]any{"season": w.caravanSeasonBoard(e.AccountID, day[:7]), "day": day, "map": w.mapID, "market": c.Markets[w.mapID], "gold": e.Gold, "capacity": c.Capacity, "used": cargoUsed(e), "rows": rows, "msg": msg}
}

func (w *World) onCaravan(s *net.Session, f proto.Frame) {
	var q caravanRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		if e := w.playerOf(s); e != nil && w.content != nil {
			w.send(e, proto.CmdS2CCaravan, f.Seq, w.caravan(e, q, dailyDate(time.Now())))
		}
	})
}
