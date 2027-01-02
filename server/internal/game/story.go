package game

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"

	"mirserver/internal/conf"
	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type StoryChoice struct {
	Label  string `json:"label"`
	Item   int    `json:"item"`
	Amount int    `json:"amount"`
	Name   string `yaml:"-" json:"name"`
	Ending string `json:"-"`
	Friend string `yaml:"-" json:"friend,omitempty"`
	Gift   int    `yaml:"-" json:"gift,omitempty"`
	Finale string `yaml:"-" json:"finale,omitempty"`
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

// Each locked decision is a point of trust. Deriving it from the prefix also
// gives existing characters their exact bonds without rewriting their saves.
func storyBonds(p store.StoryProgress) [2]int {
	var scores [2]int
	for _, id := range []int{22, 26, 30} {
		if p.Completed >= id {
			scores[(p.Second>>(id-1))&1]++
		}
	}
	return scores
}

var storyFriends = [2]string{"伊芙", "小鼓手"}

type storyEnding struct {
	Title string `json:"title"`
	Text  string `json:"text"`
}

// Rows: the person naming the boat. Columns: their trust after the final choice.
var storyEndings = [2][3]storyEnding{
	{{"无人的渡口", "伊芙把「归潮」系在岸边，独自走进了雾里。你守了一夜，只等到一只空铃。"},
		{"归潮灯市", "伊芙点亮了「归潮」。从此每逢涨潮，孩子们便沿河摆开一条卖纸灯的小街。"},
		{"双人航图", "伊芙把另一半航图交给你。「归潮」驶过最后一座灯塔，你们第一次听见海那边的晨钟。"}},
	{{"远行的鼓声", "孩子叫它「明天」，趁夜跟商队离开了。清早，门口只留下一双旧鼓槌。"},
		{"明天的乐队", "孩子叫它「明天」。酒馆成了排练室，第一支曲子里有你敲碗打的拍子。"},
		{"千帆应和", "你和鼓手在「明天」上敲响归港的暗号。十年前失散的船队，一艘接一艘地穿过了钟声。"}},
}

func storyOffer(p store.StoryProgress, index int, opt StoryChoice) StoryChoice {
	trust := storyBonds(p)[index] + 1
	opt.Friend = storyFriends[index]
	if trust >= 2 {
		opt.Gift = trust - 1
	}
	if p.Completed == 29 {
		opt.Finale = storyEndings[index][trust-1].Title
	}
	return opt
}

// Both playback paths settle the same one-shot stipend. No client-supplied
// amount, objective progress or playback duration is trusted.
func (w *World) settleScene(e *Entity, id int) string {
	ch := w.chapter(e)
	if ch == nil || ch.ID != id || id <= 20 || e.story.ScenePaid {
		return "过场已结算或章节已更新"
	}
	next := *e
	amount := ch.Gold / 10
	gold, ok := addGold(e.Gold, amount)
	if !ok {
		return "金币已达上限"
	}
	next.Gold = gold
	next.ach.Earned += amount
	next.story.ScenePaid = true
	if err := w.persistBag(&next); err != nil {
		return "保存失败，请重试"
	}
	*e = next
	w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	return fmt.Sprintf("过场旅费 +%d 金币", amount)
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
		opt := storyOffer(e.story, choice-1, ch.Choices[choice-1])
		if !w.addItem(&next, Item{TplID: opt.Item, Count: opt.Amount + opt.Gift}) {
			return "背包空间不足"
		}
		if choice == 2 {
			next.story.Second |= 1 << e.story.Completed
		}
		bonus = fmt.Sprintf(" · %s好感 +1 · %s ×%d", opt.Friend, opt.Name, opt.Amount+opt.Gift)
	}
	gold, ok := addGold(e.Gold, ch.Gold)
	if !ok {
		return "金币已达上限"
	}
	next.Gold = gold
	next.ach.Earned += ch.Gold
	next.story.ScenePaid = false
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
	if done >= 20 {
		bonds := storyBonds(e.story)
		state["bonds"] = bonds
		if current := w.chapter(e); current != nil {
			state["sceneGold"] = current.Gold / 10
			state["scenePaid"] = e.story.ScenePaid
			if len(current.Choices) > 0 {
				view := *current
				view.Choices = make([]StoryChoice, len(current.Choices))
				for i, opt := range current.Choices {
					view.Choices[i] = storyOffer(e.story, i, opt)
				}
				state["chapter"] = &view
			}
		} else if done == 30 {
			i := (e.story.Second >> 29) & 1
			state["ending"] = storyEndings[i][bonds[i]-1]
		}
	}
	if done > 0 && done <= len(chapters) {
		prev := *w.storyAt(e, done-1)
		if len(prev.Choices) > 0 {
			i := int((e.story.Second >> (done - 1)) & 1)
			prior := e.story
			prior.Completed--
			opt := storyOffer(prior, i, prev.Choices[i])
			prev.Decision = fmt.Sprintf("%s · %s ×%d · %s好感 +1", opt.Label, opt.Name, opt.Amount+opt.Gift, opt.Friend)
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
		case "scene":
			msg = w.settleScene(e, req.ID)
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
