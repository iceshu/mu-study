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

type ChainRules struct {
	Skip, Bonus int
	Rings       []proto.ChainRing
}

func (c *Content) loadChain(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg ChainRules
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if len(cfg.Rings) != 10 || cfg.Skip < 1 || cfg.Skip > 100000000 || cfg.Bonus < 1 || cfg.Bonus > 100000000 {
		return fmt.Errorf("%s: require ten rings and positive fee and bonus", path)
	}
	for i, r := range cfg.Rings {
		if _, ok := dailySlots[r.Kind]; !ok || r.Target < 1 || r.Target > 100000 || r.Gold < 1 || r.Gold > 100000000 || r.Exp < 1 || r.Exp > 1000000 || (i > 0 && (r.Gold <= cfg.Rings[i-1].Gold || r.Exp <= cfg.Rings[i-1].Exp)) {
			return fmt.Errorf("%s: invalid objective or non-increasing rewards at ring %d", path, i+1)
		}
	}
	c.Chain = cfg
	return nil
}

func (w *World) chainEnabled() bool { return w.content != nil && len(w.content.Chain.Rings) == 10 }

func (e *Entity) resetChain(date string) {
	if e.chain.Date != date {
		e.chain = store.ChainProgress{Date: date}
	}
}

func (w *World) advanceChain(e *Entity, kind string, now time.Time) bool {
	if !w.chainEnabled() || e == nil || e.Kind != "player" {
		return false
	}
	e.resetChain(dailyDate(now))
	p := &e.chain
	if p.Done >= 10 {
		return false
	}
	r := w.content.Chain.Rings[p.Done]
	if r.Kind != kind || p.Count >= r.Target {
		return false
	}
	p.Count++
	e.dirty = true
	return true
}

func (w *World) chainState(e *Entity, msg string) proto.ChainState {
	c, p := w.content.Chain, e.chain
	return proto.ChainState{Date: p.Date, Done: p.Done, Skipped: p.Skipped, Count: p.Count, Skip: c.Skip, Bonus: c.Bonus, Gold: e.Gold, Rings: c.Rings, Msg: msg}
}

func (w *World) onChain(sess *net.Session, f proto.Frame) {
	var req proto.ChainReq
	if json.Unmarshal(f.Payload, &req) != nil {
		req = proto.ChainReq{}
	}
	w.post(func(w *World) {
		e := w.playerOf(sess)
		if e == nil || !w.chainEnabled() {
			_ = sess.Send(proto.CmdS2CChain, f.Seq, proto.ChainState{Msg: "每日任务链暂未开放"})
			return
		}
		if req.Action == "season" {
			_ = sess.Send(proto.CmdS2CChain, f.Seq, proto.ChainState{Season: w.chainSeasonBoard(e.AccountID, time.Now())})
			return
		}
		msg, changed := w.chainAction(e, req, time.Now())
		_ = sess.Send(proto.CmdS2CChain, f.Seq, w.chainState(e, msg))
		if changed {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
	})
}

// Date and one-based ring are optimistic guards against stale or replayed payments.
func (w *World) chainAction(e *Entity, req proto.ChainReq, now time.Time) (string, bool) {
	e.resetChain(dailyDate(now))
	if req.Action == "season" {
		return "", false
	} else if req.Action == "info" {
		return "", false
	}
	if e.Dead || w.trades[e.ID] != nil {
		return "请复活或结束交易后再操作", false
	}
	next := *e
	p := &next.chain
	if req.Date != p.Date || req.Ring != p.Done+1 || p.Done >= 10 {
		return "任务已更新", false
	}
	cfg := w.content.Chain
	r := cfg.Rings[p.Done]
	var msg string
	leveled := false
	switch req.Action {
	case "skip":
		if p.Count >= r.Target {
			return "本环已达成，请领奖", false
		}
		if next.Gold < cfg.Skip {
			return msgNotEnoughGold, false
		}
		next.Gold -= cfg.Skip
		p.Skipped |= 1 << p.Done
		msg = fmt.Sprintf("已跳过第 %d 环 · 金币 −%d", req.Ring, cfg.Skip)
	case "claim":
		if p.Count < r.Target {
			return "本环尚未达成", false
		}
		gold := r.Gold
		if req.Ring == 10 && p.Skipped == 0 {
			gold += cfg.Bonus
		}
		balance, ok := addGold(next.Gold, gold)
		if !ok {
			return "金币已达上限", false
		}
		next.Gold = balance
		next.ach.Earned += gold
		leveled = w.applyExp(&next, r.Exp)
		msg = fmt.Sprintf("第 %d 环 · 金币 +%d · 经验 +%d", req.Ring, gold, r.Exp)
	default:
		return msgBadPayload, false
	}
	p.Done++
	p.Count = 0
	if req.Action == "claim" && p.Done == len(cfg.Rings) {
		if err := w.persistChainSeason(&next, now); err != nil {
			return "保存失败，请重试", false
		}
	} else if err := w.persistBag(&next); err != nil {
		return "保存失败，请重试", false
	}
	*e = next
	if req.Action == "claim" {
		w.sendExpGain(e, leveled)
	}
	return msg, true
}
