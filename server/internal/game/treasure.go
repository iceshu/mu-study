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

const (
	tplTreasure = 208
	tplAdvanced = 209
)

type TreasureConfig struct{ Cap, Elite, Boss, Advanced, Ambush, Guardian, Gold int }

func (c *Content) loadTreasure(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) && c.Items[tplTreasure].Name == "" {
		return nil
	}
	t := &c.Treasure
	if err := readYAML(path, t); err != nil {
		return err
	}
	g := c.Monsters[t.Guardian]
	if t.Cap < 1 || t.Cap > 100 || t.Gold < 1 || t.Gold > 1000000 ||
		!monsterFights(g) || g.Boss || g.Static ||
		c.Items[tplTreasure].Type != "treasure" || c.Items[tplAdvanced].Type != "treasure" ||
		c.Items[tplBless].Name == "" || c.Items[101].Type != "hp" {
		return fmt.Errorf("treasure.yaml: invalid economy or template")
	}
	for _, p := range []int{t.Elite, t.Boss, t.Advanced, t.Ambush} {
		if p < 0 || p > 100 {
			return fmt.Errorf("treasure.yaml: invalid chance %d", p)
		}
	}
	return nil
}

func (w *World) digsLeft(e *Entity, now time.Time) int {
	left := w.content.Treasure.Cap
	if t := e.ach.Treasure; t.Day == dailyDate(now) {
		left -= t.Used
	}
	return max(0, left)
}

// Bound retries on fragmented maps; never consume a chart without a path.
func (w *World) treasureSpot(e *Entity, t *store.Treasure) bool {
	m := w.terrain
	if m == nil {
		return false
	}
	for range 64 {
		x, y := w.rollIntn(m.Width()), w.rollIntn(m.Height())
		if !w.IsWalkable(x, y) || w.inSafeZone(x, y) || chebyshevXY(x, y, e.X, e.Y) < 8 {
			continue
		}
		if _, ok := m.FindPath(e.X, e.Y, x, y); ok {
			t.Map, t.X, t.Y = w.mapID, x, y
			return true
		}
	}
	return false
}

func (w *World) treasureBlock(e *Entity, now time.Time) string {
	if e.Dead || w.instance || w.trades[e.ID] != nil || petrified(e, now) {
		return "请先复活、解除控制、退出副本或结束交易"
	}
	if w.digsLeft(e, now) == 0 {
		return "今日挖宝次数已用完"
	}
	return ""
}

func (w *World) openTreasure(e *Entity, id int, now time.Time) string {
	if msg := w.treasureBlock(e, now); msg != "" {
		return msg
	}
	next := *e
	t := &next.ach.Treasure
	if t.Stage != 0 {
		return "请先完成当前藏宝图"
	}
	if !consumeOne(&next, id) {
		return msgNoItem
	}
	t.Stage, t.Stages = 1, 1
	if id == tplAdvanced {
		t.Stages = 3
	}
	if !w.treasureSpot(e, t) {
		return "没有可达的藏宝点，请换个地方"
	}
	if err := w.persistBag(&next); err != nil {
		return "保存失败，请重试"
	}
	*e = next
	w.sendTreasure(e, 0, now, "", false, true)
	return ""
}

// Commit loot, daily usage and the next stage together before spawning guards.
func (w *World) digTreasure(e *Entity, now time.Time) (string, bool) {
	if msg := w.treasureBlock(e, now); msg != "" {
		return msg, false
	}
	next := *e
	t := &next.ach.Treasure
	if t.Stage == 0 || t.Map != w.mapID || chebyshevXY(e.X, e.Y, t.X, t.Y) > 1 || !w.IsWalkable(t.X, t.Y) || w.inSafeZone(e.X, e.Y) {
		return "请到藏宝点挖掘", false
	}
	c := w.content.Treasure
	mult := 1
	if t.Stages == 3 {
		mult = t.Stage + 1
	}
	gold := c.Gold * mult
	exact := false
	if _, ok := w.field(); ok && e.X == t.X && e.Y == t.Y {
		gold += c.Gold / 2
		exact = true
	}
	balance, ok := addGold(e.Gold, gold)
	if !ok {
		return "金币已达上限", false
	}
	next.Gold = balance
	next.ach.Earned += gold
	msg := fmt.Sprintf("金币 +%d", gold)
	if exact {
		msg = "精准挖掘 · " + msg
	}
	rewards := []Item{{TplID: tplBless, Count: mult}, {TplID: 101, Count: mult}}
	if t.Stages == 1 && w.rollIntn(100) < c.Advanced {
		rewards = append(rewards, Item{TplID: tplAdvanced, Count: 1})
	}
	for _, it := range rewards {
		if !w.addItem(&next, it) {
			return msgBagFull, false
		}
		msg += fmt.Sprintf(" · %s ×%d", w.content.Items[it.TplID].Name, it.Count)
	}
	x, y := t.X, t.Y
	if t.Day != dailyDate(now) {
		t.Day, t.Used = dailyDate(now), 0
	}
	t.Used++
	if t.Stage < t.Stages {
		t.Stage++
		if !w.treasureSpot(e, t) {
			return "无法定位下一处宝藏，请重试", false
		}
	} else {
		*t = store.Treasure{Day: t.Day, Used: t.Used}
	}
	if err := w.persistCountSeason(&next, now, store.TreasureSeason, w.content.TreasureSeason); err != nil {
		return "保存失败，请重试", false
	}
	*e = next
	w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	ambush := false
	if w.rollIntn(100) < c.Ambush {
		for _, dx := range []int{0, 1, -1} {
			if !w.IsWalkable(x+dx, y) || w.inSafeZone(x+dx, y) {
				continue
			}
			if m := w.spawnMonster(c.Guardian, x+dx, y, -1, 2); m != nil {
				m.TargetID = e.ID
				m.guardianUntil = now.Add(3 * time.Minute)
				ambush = true
			}
		}
	}
	return msg, ambush
}

func (w *World) sendTreasure(e *Entity, seq uint32, now time.Time, msg string, ambush, revealed bool) {
	t := e.ach.Treasure
	w.send(e, proto.CmdS2CTreasure, seq, map[string]any{
		"field": w.fieldInfo(e, now),
		"mapId": t.Map, "x": t.X, "y": t.Y, "stage": t.Stage, "stages": t.Stages,
		"baseGold": w.content.Treasure.Gold, "advancedPct": w.content.Treasure.Advanced, "ambushPct": w.content.Treasure.Ambush,
		"season": w.treasureSeasonBoard(e.AccountID, now),
		"left":   w.digsLeft(e, now), "msg": msg, "ambush": ambush, "revealed": revealed,
	})
}

func (w *World) onTreasure(s *net.Session, f proto.Frame) {
	var q struct{ Action string }
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil || w.content == nil {
			return
		}
		now := time.Now()
		msg, ambush := "", false
		switch q.Action {
		case "info":
		case "cave", "claimCave", "leaveCave":
			switch q.Action {
			case "cave":
				msg = w.enterCave(e, now)
				if msg == "" {
					return
				}
			case "claimCave":
				msg = w.claimCave(e, now)
			case "leaveCave":
				if w.cave == nil || w.returnHome(e) {
					return
				}
				msg = "暂时无法离开"
			}
			w.sendField(e, now, msg)
			return
		case "dig":
			msg, ambush = w.digTreasure(e, now)
		default:
			msg = msgBadPayload
		}
		w.sendTreasure(e, f.Seq, now, msg, ambush, false)
	})
}
