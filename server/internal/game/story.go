package game

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"

	"mirserver/internal/conf"
	"mirserver/internal/net"
	"mirserver/internal/proto"
)

type StoryChoice struct {
	Label  string `json:"label"`
	Item   int    `json:"item"`
	Amount int    `json:"amount"`
	Name   string `yaml:"-" json:"name"`
	Ending string `json:"-"`
}

// IDs are permanent, append-only: saved progress is a completed prefix.
type Chapter struct {
	Choices   []StoryChoice `json:"choices,omitempty"`
	Alternate *Chapter      `json:"-"`
	Decision  string        `yaml:"-" json:"decision,omitempty"`
	Outcome   string        `yaml:"-" json:"outcome,omitempty"`
	ID        int           `json:"id"`
	Title     string        `json:"title"`
	Speaker   string        `json:"speaker"`
	Lines     []string      `json:"lines"`
	Kind      string        `json:"kind"`
	Map       string        `json:"map"`
	Target    int           `json:"target"`
	Goal      int           `json:"goal"`
	Gold      int           `json:"gold"`
	Objective string        `yaml:"-" json:"objective"`
	Region    string        `yaml:"-" json:"region"`
}

func (c *Content) loadStory(dir string) error {
	path := filepath.Join(dir, "story.yaml")
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	if err := readYAML(path, &c.Story); err != nil {
		return err
	}
	var world struct {
		Maps []conf.MapDef `yaml:"maps"`
	}
	if err := readYAML(filepath.Join(dir, "server.yaml"), &world); err != nil {
		return err
	}
	if len(c.Story) != 30 {
		return fmt.Errorf("story.yaml: expected 30 chapters")
	}
	for i := range c.Story {
		ch := &c.Story[i]
		if len(ch.Choices) != 0 && len(ch.Choices) != 2 {
			return fmt.Errorf("story: expected two choices at %d", ch.ID)
		}
		for j := range ch.Choices {
			opt := &ch.Choices[j]
			opt.Name = c.Items[opt.Item].Name
			if opt.Name == "" || opt.Label == "" || opt.Ending == "" || opt.Amount < 1 || opt.Amount > 99 {
				return fmt.Errorf("story: invalid choice at %d", ch.ID)
			}
		}
		if alt := ch.Alternate; alt != nil {
			if i == 0 || len(c.Story[i-1].Choices) != 2 || ch.Kind != "kill" || alt.Target == ch.Target {
				return fmt.Errorf("story: invalid fork at %d", ch.ID)
			}
			*alt = Chapter{ID: ch.ID, Map: ch.Map, Kind: ch.Kind, Gold: ch.Gold, Title: alt.Title, Speaker: alt.Speaker, Lines: alt.Lines, Target: alt.Target, Goal: alt.Goal}
		}
		for _, ch := range []*Chapter{ch, ch.Alternate} {
			if ch == nil {
				continue
			}
			for _, m := range world.Maps {
				if m.ID == ch.Map {
					ch.Region = m.Name
				}
			}
			switch ch.Kind {
			case "kill":
				for _, s := range c.Spawns {
					if s.Map == ch.Map && s.TplID == ch.Target {
						ch.Objective = "击败" + c.Monsters[s.TplID].Name
						break
					}
				}
			case "talk":
				if n, ok := c.NPCs[ch.Target]; ok && n.Map == ch.Map && ch.Goal == 1 {
					ch.Objective = fmt.Sprintf("与%s交谈 (%d,%d)", n.Name, n.X, n.Y)
				}
			case "reach":
				if ch.Goal == 1 && ch.Target == 0 {
					ch.Objective = "抵达" + ch.Region
				}
			case "collect":
				if it, ok := c.Items[ch.Target]; ok {
					ch.Objective = "持有" + it.Name
				}
			}
			if ch.ID != i+1 || ch.Title == "" || ch.Speaker == "" || len(ch.Lines) < 2 || ch.Objective == "" || ch.Region == "" || ch.Goal < 1 || ch.Gold < 1 || ch.Gold > 1000000 {
				return fmt.Errorf("story.yaml: invalid chapter %d", i+1)
			}
		}
	}
	return nil
}

// Resolve from immutable content for both active tasks and recaps.
func (w *World) storyAt(e *Entity, index int) *Chapter {
	ch := &w.content.Story[index]
	if ch.Alternate != nil && e.story.Second&(1<<(index-1)) != 0 {
		return ch.Alternate
	}
	return ch
}

func (w *World) chapter(e *Entity) *Chapter {
	if w.content == nil || e.story.Completed < 0 || e.story.Completed >= len(w.content.Story) {
		return nil
	}
	return w.storyAt(e, e.story.Completed)
}

func (w *World) storyEvent(e *Entity, kind string, target int) {
	ch := w.chapter(e)
	if ch == nil || ch.Kind != kind || ch.Target != target || ch.Map != w.mapID || e.story.Count >= ch.Goal {
		return
	}
	e.story.Count++
	e.dirty = true
	w.sendStory(e, 0, "")
}

// Reach latches on arrival; possession is reversible and rechecked at claim.
func (w *World) refreshStory(e *Entity) bool {
	ch := w.chapter(e)
	if ch == nil {
		return false
	}
	old := e.story.Count
	switch ch.Kind {
	case "reach":
		if w.mapID == ch.Map {
			e.story.Count = 1
		}
	case "collect":
		e.story.Count = min(ch.Goal, bagCount(e, ch.Target))
	}
	if old == e.story.Count {
		return false
	}
	e.dirty = true
	return true
}

func (w *World) claimStory(e *Entity, id, choice int) string {
	ch := w.chapter(e)
	if ch == nil || ch.ID != id {
		return "章节已更新"
	}
	w.refreshStory(e)
	if e.story.Count < ch.Goal {
		return "目标尚未完成"
	}
	if len(ch.Choices) == 0 && choice != 0 || len(ch.Choices) > 0 && (choice < 1 || choice > len(ch.Choices)) {
		return "请确认剧情选择"
	}
	next := *e
	bonus := ""
	if choice != 0 {
		opt := ch.Choices[choice-1]
		if !w.addItem(&next, Item{TplID: opt.Item, Count: opt.Amount}) {
			return "背包空间不足"
		}
		if choice == 2 {
			next.story.Second |= 1 << e.story.Completed
		}
		bonus = fmt.Sprintf(" · %s ×%d", opt.Name, opt.Amount)
	}
	gold, ok := addGold(e.Gold, ch.Gold)
	if !ok {
		return "金币已达上限"
	}
	next.Gold = gold
	next.ach.Earned += ch.Gold
	next.story.Completed++
	next.story.Count = 0
	w.refreshStory(&next)
	if err := w.persistBag(&next); err != nil {
		return "保存失败，请重试"
	}
	*e = next
	w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	return fmt.Sprintf("第 %d 章完成 · +%d 金币", id, ch.Gold) + bonus
}
func (w *World) storyState(e *Entity, msg string) map[string]any {
	chapters, done := w.content.Story, e.story.Completed
	state := map[string]any{"chapter": w.chapter(e), "completed": done, "total": len(chapters), "count": e.story.Count, "msg": msg}
	if done > 0 && done <= len(chapters) {
		prev := *w.storyAt(e, done-1)
		if len(prev.Choices) > 0 {
			opt := prev.Choices[(e.story.Second>>(done-1))&1]
			prev.Decision = fmt.Sprintf("%s · %s ×%d", opt.Label, opt.Name, opt.Amount)
			prev.Outcome = opt.Ending
			prev.Choices = nil
		}
		state["previous"] = prev
	}
	// Preview the task and reward without revealing future dialogue.
	if done >= 0 && done < len(chapters)-1 {
		next := chapters[done+1]
		if next.Alternate != nil {
			state["routes"] = []string{next.Title, next.Alternate.Title}
		}
		state["next"] = map[string]any{"title": next.Title, "region": next.Region, "objective": next.Objective, "goal": next.Goal, "gold": next.Gold}
	}
	return state
}

func (w *World) sendStory(e *Entity, seq uint32, msg string) {
	w.send(e, proto.CmdS2CStory, seq, w.storyState(e, msg))
}
func (w *World) onStory(s *net.Session, f proto.Frame) {
	var req struct {
		Action string
		ID     int
		Choice int
	}
	if json.Unmarshal(f.Payload, &req) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil || w.content == nil || len(w.content.Story) == 0 {
			return
		}
		msg := ""
		switch req.Action {
		case "claim":
			msg = w.claimStory(e, req.ID, req.Choice)
		case "info":
			w.refreshStory(e)
		default:
			return
		}
		w.sendStory(e, f.Seq, msg)
	})
}
