package game

import (
	"encoding/json"
	"errors"
	"strings"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type pvpRequest struct {
	Board, Action, Target string
	ID                    int64
	Gold                  int
}

func (w *World) contractKill(a, b *Entity, now time.Time) {
	db, ok := w.players.(*store.SQLiteStore)
	if !ok || w.instance || w.war != nil || a.AccountID <= 0 || b.AccountID <= 0 || a.AccountID == b.AccountID || a.Kind != "player" || b.Kind != "player" {
		return
	}
	done, err := db.ContractKill(a.AccountID, b.AccountID, now.Unix())
	if err != nil {
		if w.log != nil {
			w.log.Error("contract kill", "err", err)
		}
		return
	}
	if done {
		w.send(a, proto.CmdS2CSysNotice, 0, proto.SysNotice{Kind: "system", Text: "追猎成功！请到野外悬赏板领奖"})
	}
}

func (w *World) contractAction(db *store.SQLiteStore, e *Entity, q pvpRequest, now time.Time) (string, error) {
	if q.Action == "info" {
		return "", nil
	}
	if w.instance || w.trades[e.ID] != nil {
		return "请在普通地图结束交易后操作", nil
	}
	p := store.PlayerData{AccountID: e.AccountID}
	if q.Action == "post" {
		if q.Gold < 1000 || q.Gold > 100000 || q.Gold > e.Gold {
			return "赏金需为 1000–100000，且余额充足", nil
		}
		p = w.snapshotPlayer(e)
		p.Gold -= q.Gold
	}
	err := db.ContractAction(p, q.Action, strings.TrimSpace(q.Target), q.Gold, q.ID, now.Unix())
	if errors.Is(err, store.ErrPvP) {
		return "目标无效、同账号、重复或订单已变化", nil
	}
	if err != nil {
		return "", err
	}
	switch q.Action {
	case "post":
		e.Gold = p.Gold
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		return "已发布，赏金已托管", nil
	case "accept":
		return "已接单，在野外击败目标一次", nil
	default:
		return "赏金已寄往邮箱", nil
	}
}

func (w *World) cupFight(a, b store.Fighter) ([][2]int, bool) {
	entity := func(f store.Fighter) *Entity {
		return &Entity{MaxHP: f.HP, DmgMin: f.Low, Atk: f.Atk, Def: f.Def, Matk: f.Magic, Mdef: f.Resist}
	}
	x, y := entity(a), entity(b)
	rounds, win := w.spar(x, y)
	return rounds, win == x
}
func (w *World) tickPvP(now time.Time) error {
	db, ok := w.players.(*store.SQLiteStore)
	if !ok {
		return nil
	}
	if err := db.ExpireContracts(now.Unix()); err != nil {
		return err
	}
	starts, err := db.DueCups(now.Unix())
	if err != nil {
		return err
	}
	season := ""
	if w.content != nil && len(w.content.DuelSeason) > 0 {
		season = raceMonth(now)
	}
	for _, start := range starts {
		if err = db.AdvanceCup(start, now.Unix(), season, w.cupFight); err != nil {
			return err
		}
	}
	return nil
}

// Five-minute slots. Reserve the first 90s for matches and viewing results.
func cupSlot(now int64) int64 {
	start := now - now%300
	if now >= start+90 {
		start += 300
	}
	return start
}

func (w *World) cupBoard(db *store.SQLiteStore, e *Entity, q pvpRequest, now time.Time, out map[string]any) error {
	at := now.Unix()
	start := cupSlot(at)
	f := store.Fighter{ID: e.AccountID, HP: e.MaxHP, Low: e.DmgMin, Atk: e.Atk, Def: e.Def, Magic: e.Matk, Resist: e.Mdef}
	action := q.Action
	if action != "info" && (q.ID != start || w.instance || e.HP <= 0 || w.content.Duel.Seconds == 0) {
		action = "info"
		out["msg"] = "场次已变化或当前无法报名"
	}
	c, err := db.CupAction(start, at, dailyDate(time.Unix(start, 0)), action, f)
	if errors.Is(err, store.ErrPvP) {
		out["msg"] = "报名已关闭、已满或今日已参赛"
	} else if err != nil {
		return err
	}
	phase, deadline := "报名中", start
	if at >= start {
		phase, deadline = "等待决赛", start+store.CupInterval
		if c.Finished || len(c.Fighters) < 2 {
			phase, deadline = "本场结束", start+90
			if len(c.Fighters) < 2 {
				phase = "人数不足 · 流赛"
			}
		}
	}
	names, alive := []string{}, []string{}
	status := "观战"
	for _, p := range c.Fighters {
		names = append(names, p.Name)
		if p.ID == e.AccountID {
			status = "已报名"
			if c.Round > 0 {
				status = "已淘汰"
			} else if c.Finished {
				status = "已退还次数"
			}
		}
	}
	for _, p := range c.Alive {
		alive = append(alive, p.Name)
		if p.ID == e.AccountID {
			status = "晋级"
			if c.Finished {
				status = "冠军"
			}
		}
	}
	out["id"], out["phase"], out["seconds"], out["status"] = start, phase, max(int64(0), deadline-at), status
	out["names"], out["alive"], out["matches"] = names, alive, c.Log
	return nil
}
func (w *World) pvpBoard(e *Entity, q pvpRequest, now time.Time) map[string]any {
	out := map[string]any{"board": q.Board, "msg": ""}
	db, ok := w.players.(*store.SQLiteStore)
	if !ok || w.content == nil {
		out["msg"] = "暂未开放"
		return out
	}
	err := w.tickPvP(now)
	if err == nil {
		switch q.Board {
		case "contracts":
			out["msg"], err = w.contractAction(db, e, q, now)
			if err == nil {
				out["rows"], err = db.Contracts(e.AccountID, now.Unix())
				out["gold"] = e.Gold
			}
		case "cup":
			err = w.cupBoard(db, e, q, now, out)
		default:
			out["msg"] = "无效面板"
		}
	}
	if err != nil {
		if w.log != nil {
			w.log.Error("pvp board", "err", err)
		}
		out["msg"] = "服务繁忙，请刷新核对"
	}
	return out
}
func (w *World) onPvP(s *net.Session, f proto.Frame) {
	var q pvpRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		if e := w.playerOf(s); e != nil {
			w.send(e, proto.CmdS2CPvP, f.Seq, w.pvpBoard(e, q, time.Now()))
		}
	})
}
