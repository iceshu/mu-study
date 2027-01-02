package game

import (
	"context"
	"encoding/json"
	"fmt"
	"sort"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type PriceWatchConfig struct {
	Limit           int `yaml:"limit"`
	CooldownMinutes int `yaml:"cooldownMinutes"`
}

type priceRequest struct {
	Action string `json:"action"`
	ID     int    `json:"id"`
	Price  int    `json:"price"`
}

type watchItem struct {
	ID    int    `json:"id"`
	Name  string `json:"name"`
	Price int    `json:"price"`
}

func (w *World) priceWatch(e *Entity, q priceRequest) map[string]any {
	fail := func(msg string) map[string]any { return map[string]any{"msg": msg} }
	c := w.content.PriceWatch
	if q.Action == "info" && q.ID == 0 {
		q.ID = 201
	}
	_, known := w.content.Items[q.ID]
	if (!known && q.Action == "set") || q.ID <= 0 {
		return fail("物品不存在")
	}
	msg := ""
	switch q.Action {
	case "info":
	case "set":
		if q.Price < 1 || q.Price > w.realm.market.MaxPrice {
			return fail("请输入有效单价")
		}
		msg = "已保存监控"
	case "remove":
		msg = "已取消监控"
	default:
		return fail(msgBadPayload)
	}
	watches, history, err := w.realm.marketDB.PriceWatch(context.Background(), e.AccountID, q.Action, q.ID, q.Price, c.Limit)
	if err == store.ErrWatchLimit {
		return fail(err.Error())
	}
	if err != nil {
		w.log.Error("price watch", "err", err)
		return fail("行情暂不可用")
	}
	items := make([]watchItem, 0, len(w.content.Items))
	for id, t := range w.content.Items {
		items = append(items, watchItem{id, t.Name, watches[id]})
	}
	// Keep retired templates removable so their slots are never stranded.
	for id, price := range watches {
		if _, ok := w.content.Items[id]; !ok {
			items = append(items, watchItem{id, fmt.Sprintf("已停用 #%d", id), price})
		}
	}
	if !known && watches[q.ID] == 0 {
		if q.Action != "remove" {
			return fail("物品不存在")
		}
		items = append(items, watchItem{q.ID, fmt.Sprintf("已停用 #%d", q.ID), 0})
	}
	sort.Slice(items, func(i, j int) bool {
		a, b := items[i], items[j]
		if (a.Price > 0) != (b.Price > 0) {
			return a.Price > 0
		}
		return a.ID < b.ID
	})
	floor, err := w.realm.marketDB.MarketFloor(context.Background(), e.AccountID, q.ID)
	if err != nil {
		w.log.Error("market floor", "err", err)
	}
	daily, err := w.realm.marketDB.Daily(context.Background(), q.ID)
	if err != nil {
		return fail("日行情暂不可用")
	}
	hours, err := w.realm.marketDB.Hourly(context.Background(), q.ID)
	if err != nil {
		return fail("小时行情暂不可用")
	}
	return map[string]any{"hourly": hours, "daily": daily, "floor": floor, "items": items, "id": q.ID, "history": history, "limit": c.Limit, "cooldown": c.CooldownMinutes, "msg": msg, "count": len(watches)}
}

func (w *World) onPriceWatch(s *net.Session, f proto.Frame) {
	var q priceRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil || w.realm == nil || w.realm.marketDB == nil || w.content == nil {
			return
		}
		w.send(e, proto.CmdS2CPriceWatch, f.Seq, w.priceWatch(e, q))
	})
}
