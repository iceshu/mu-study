package game

import (
	"encoding/json"
	"fmt"
	"os"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

const maxRebirth = 10
const firstRebirthTitle = 41

type RebirthRules struct {
	Level, Gold, Gems, Points, Percent int
	Titles                             []string
}

func (c *Content) loadRebirth(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	} // legacy content: feature disabled
	r := &c.Rebirth
	if err := readYAML(path, r); err != nil {
		return err
	}
	if r.Level < 2 || r.Gold < 1 || r.Gold > 100000000 || r.Gems < 1 || r.Gems > 99 || r.Points < 1 || r.Points > 10000 || r.Percent < 1 || r.Percent > 100 || len(r.Titles) != maxRebirth || c.Items[tplBless].Type != "jewel" {
		return fmt.Errorf("invalid rebirth rules: %s", path)
	}
	for _, a := range c.Achievements {
		if a.ID >= firstRebirthTitle && a.ID < firstRebirthTitle+maxRebirth {
			return fmt.Errorf("reserved rebirth title id %d", a.ID)
		}
	}
	for i, t := range r.Titles {
		if t == "" {
			return fmt.Errorf("missing rebirth title %d", i+1)
		}
		c.Achievements = append(c.Achievements, Achievement{ID: firstRebirthTitle + i, Group: "成长", Metric: "rebirth", Goal: i + 1, Name: fmt.Sprintf("转生%d", i+1), Title: t})
	}
	return nil
}

func (w *World) rebirthOffer(e *Entity) *proto.RebirthOffer {
	if w.catalog() == nil || w.content.Rebirth.Level == 0 {
		return nil
	}
	r := w.content.Rebirth
	o := &proto.RebirthOffer{Max: maxRebirth, Level: r.Level, Points: r.Points, Percent: r.Percent, GemID: tplBless}
	if n := e.Rebirth + 1; n <= maxRebirth {
		cl := classOf(w.content, e.Class)
		o.Base = &proto.RebirthBase{Str: cl.Str, Agi: cl.Agi, Vit: cl.Vit, Ene: cl.Ene}
		o.Gold = n * r.Gold
		o.Gems = n * r.Gems
		o.Title = r.Titles[n-1]
	}
	return o
}

// Called on the world loop. The confirmation must match the displayed tier and prices.
func (w *World) tryRebirth(e *Entity, q proto.RebirthRequest, now time.Time) string {
	o := w.rebirthOffer(e)
	switch {
	case o == nil || w.players == nil || e.AccountID == 0:
		return "转生暂不可用"
	case e.Rebirth >= o.Max:
		return "已达转生上限"
	case q.Next != e.Rebirth+1 || q.Gold != o.Gold || q.Gems != o.Gems:
		return "转生条件已变更，请重新确认"
	case e.Level < o.Level:
		return "等级不足"
	case w.instance || w.dungeon != nil || w.duel != nil || w.tower != nil:
		return "请先离开副本"
	case e.Dead || e.HP <= 0 || e.PKMode || now.Sub(e.LastCombatAt) < 4*time.Second:
		return "请先脱离战斗"
	case w.trades[e.ID] != nil:
		return "请先结束交易"
	case e.Gold < o.Gold || bagCount(e, tplBless) < o.Gems:
		return "金币或祝福宝石不足"
	}
	// Inv is a fixed array; only scalar fields and whole slots change on the copy.
	next := *e
	next.Gold -= o.Gold
	for i := 0; i < o.Gems; i++ {
		consumeOne(&next, tplBless)
	}
	next.Level, next.Exp = 1, 0
	next.Rebirth++
	next.Talents = [6]int{}
	next.TalentRevision++
	applyClassBase(w.content, &next)
	next.FreePoints = next.Rebirth * o.Points
	next.ach.Unlocked |= Achievement{ID: firstRebirthTitle + e.Rebirth}.bit()
	w.recompute(&next, true)
	if err := w.persistBag(&next); err != nil {
		return "转生保存失败，请重试"
	}
	*e = next
	w.reportMarriage(e)
	w.reportMentor(e)
	return ""
}

func (w *World) onRebirth(s *net.Session, f proto.Frame) {
	var q proto.RebirthRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil {
			return
		}
		msg := w.tryRebirth(e, q, time.Now())
		ok := msg == ""
		if ok {
			r := w.content.Rebirth
			msg = fmt.Sprintf("转生%d成功 · 解锁〈%s〉 · 重发%d点 · 永久加成+%d%%", e.Rebirth, r.Titles[e.Rebirth-1], e.FreePoints, e.Rebirth*r.Percent)
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
			w.send(e, proto.CmdS2CSkillSync, 0, skillSyncOf(w, e))
			w.sendAchievements(e, 0, []int{firstRebirthTitle + e.Rebirth - 1}, "")
			w.broadcastTitle(e)
		}
		w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
		w.send(e, proto.CmdS2CRebirthResult, f.Seq, map[string]any{"ok": ok, "msg": msg, "rebirth": e.Rebirth})
	})
}
