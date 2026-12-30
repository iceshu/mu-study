package game

import (
	"encoding/json"
	"fmt"
	"os"
	"strings"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

type advanceStage struct {
	Level, Kills, Percent int
	Titles                map[int]string
}

func (c *Content) loadAdvancement(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var stages []advanceStage
	if err := readYAML(path, &stages); err != nil {
		return err
	}
	if len(stages) < 1 || len(stages) > 3 {
		return fmt.Errorf("advance.yaml: expected 1–3 stages")
	}
	var prev advanceStage
	for i, s := range stages {
		if s.Level <= prev.Level || s.Kills < 1 || s.Kills > 100000 || s.Percent <= prev.Percent || s.Percent > 100 {
			return fmt.Errorf("advance.yaml: invalid tier %d", i+1)
		}
		// Admin-created classes opt in by adding titles across all stages.
		if len(s.Titles) == 0 || len(s.Titles) != len(stages[0].Titles) {
			return fmt.Errorf("advance.yaml: inconsistent classes at tier %d", i+1)
		}
		for id := range stages[0].Titles {
			if strings.TrimSpace(s.Titles[id]) == "" {
				return fmt.Errorf("advance.yaml: missing title for class %d tier %d", id, i+1)
			}
		}
		prev = s
	}
	c.Advancement = stages
	return nil
}

func (w *World) advanceStage(e *Entity, tier int) *advanceStage {
	if w.catalog() == nil || tier < 1 || tier > len(w.content.Advancement) {
		return nil
	}
	s := &w.content.Advancement[tier-1]
	if s.Titles[e.Class] == "" {
		return nil
	}
	return s
}
func (w *World) advancePercent(e *Entity) int {
	if s := w.advanceStage(e, e.trial.Tier); s != nil {
		return s.Percent
	}
	return 0
}
func (w *World) advanceBadge(e *Entity) string {
	if s := w.advanceStage(e, e.trial.Tier); s != nil {
		return fmt.Sprintf("◆%d·%s", e.trial.Tier, s.Titles[e.Class])
	}
	return ""
}
func (w *World) advanceState(e *Entity) *proto.Advancement {
	if w.advanceStage(e, 1) == nil {
		return nil
	}
	a := &proto.Advancement{Tier: e.trial.Tier, Kills: e.trial.Kills, Badge: w.advanceBadge(e)}
	for _, s := range w.content.Advancement {
		a.Stages = append(a.Stages, proto.AdvanceStage{Level: s.Level, Goal: s.Kills, Percent: s.Percent, Title: s.Titles[e.Class]})
	}
	return a
}

// Only the killing player progresses. No banking before the gate or into the next trial.
func (w *World) advanceKill(e *Entity) {
	s := w.advanceStage(e, e.trial.Tier+1)
	if s == nil || w.instance || e.Dead || e.Level < s.Level || e.trial.Kills >= s.Kills {
		return
	}
	e.trial.Kills++
	e.dirty = true
	if e.sess != nil {
		w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
	}
}
func (w *World) claimAdvance(e *Entity, tier int) string {
	s := w.advanceStage(e, tier)
	if s == nil || tier != e.trial.Tier+1 {
		return "进阶阶段已更新"
	}
	if e.Dead || e.Level < s.Level || e.trial.Kills < s.Kills {
		return "未达成试炼条件"
	}
	next := *e
	next.trial.Tier = tier
	next.trial.Kills = 0
	w.recompute(&next, false)
	if err := w.persistBag(&next); err != nil {
		return "保存失败，请重试"
	}
	*e = next
	return ""
}
func (w *World) onClassAdvance(sess *net.Session, f proto.Frame) {
	var req struct{ Tier int }
	if json.Unmarshal(f.Payload, &req) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(sess)
		if e == nil {
			return
		}
		msg := w.claimAdvance(e, req.Tier)
		if msg == "" {
			w.publishDefense(e)
			w.broadcastTitle(e)
			msg = "进阶成功 · " + w.advanceBadge(e)
		}
		state := w.attrSyncOf(e)
		state.AdvanceMsg = msg
		w.send(e, proto.CmdS2CAttrSync, f.Seq, state)
	})
}
