package game

import (
	"testing"
	"time"
)

func TestStoryChain(t *testing.T) {
	w := codexWorld(t)
	e := &Entity{Kind: "player", Class: 1, Level: 1}
	total := 0
	if len(w.content.Story) != 30 {
		t.Fatal("missing story")
	}
	for _, ch := range w.content.Story {
		if w.chapter(e).ID != ch.ID || e.story.Count != 0 {
			t.Fatal(ch, e.story)
		}
		state := w.storyState(e, "")
		prev, hasPrev := state["previous"].(Chapter)
		if hasPrev != (ch.ID > 1) || hasPrev && prev.ID != ch.ID-1 {
			t.Fatal("wrong recap", state)
		}
		next, hasNext := state["next"].(map[string]any)
		if hasNext != (ch.ID < len(w.content.Story)) || hasNext && (next["title"] != w.content.Story[ch.ID].Title || next["gold"] != w.content.Story[ch.ID].Gold || next["lines"] != nil) {
			t.Fatal("wrong preview", state)
		}
		choice := min(1, len(ch.Choices))
		w.claimStory(e, ch.ID+1, choice)
		w.mapID = "elsewhere"
		w.storyEvent(e, ch.Kind, ch.Target)
		w.claimStory(e, ch.ID, choice)
		if e.story.Count != 0 || e.Gold != total {
			t.Fatal("premature credit", ch)
		}
		w.mapID = ch.Map
		switch ch.Kind {
		case "reach":
			w.refreshStory(e)
		case "kill", "talk":
			w.storyEvent(e, ch.Kind, ch.Target+1)
			if e.story.Count != 0 {
				t.Fatal("wrong target")
			}
			for i := 1; i <= ch.Goal+1; i++ {
				w.storyEvent(e, ch.Kind, ch.Target)
				if e.story.Count != min(i, ch.Goal) {
					t.Fatal(ch, e.story)
				}
			}
		case "collect":
			e.Inv[0] = Item{TplID: ch.Target, Count: ch.Goal + 2}
			w.refreshStory(e)
			e.Inv[0].Count = ch.Goal - 1
			w.claimStory(e, ch.ID, choice)
			if e.story.Count != ch.Goal-1 || e.Gold != total {
				t.Fatal("stale possession accepted")
			}
			e.Inv[0].Count++
			w.refreshStory(e)
		}
		if e.story.Count != ch.Goal {
			t.Fatal(ch, e.story)
		}
		w.claimStory(e, ch.ID, choice)
		w.claimStory(e, ch.ID, choice)
		total += ch.Gold
		if e.Gold != total || e.story.Completed != ch.ID {
			t.Fatal("reward", ch, e.story, e.Gold)
		}
	}
	ending := w.storyState(e, "")
	if ending["previous"].(Chapter).ID != 30 || ending["next"] != nil {
		t.Fatal("wrong epilogue", ending)
	}
	if w.chapter(e) != nil {
		t.Fatal("not finished")
	}
}
func TestStoryForks(t *testing.T) {
	w := codexWorld(t)
	for _, id := range []int{22, 26, 30} {
		for _, choice := range []int{1, 2} {
			e := &Entity{Kind: "player", AccountID: 1, Class: 1, Level: 1}
			e.story.Completed = id - 1
			e.story.Count = 1
			ch := w.chapter(e)
			opt := ch.Choices[choice-1]
			for _, bad := range []int{-1, 0, 3} {
				w.claimStory(e, id, bad)
			}
			w.players = failingBagStore{}
			w.claimStory(e, id, choice)
			w.players = nil
			if e.story.Completed != id-1 || e.story.Second != 0 || e.Gold != 0 || bagCount(e, opt.Item) != 0 || e.codex.Items[opt.Item] {
				t.Fatal("invalid choice or failed write leaked", id)
			}
			for i := range e.Inv {
				e.Inv[i] = Item{TplID: 101, Count: 1}
			}
			w.claimStory(e, id, choice)
			if e.story.Completed != id-1 || e.Gold != 0 {
				t.Fatal("full bag consumed choice")
			}
			e.Inv = [bagSize]Item{}
			w.claimStory(e, id, choice)
			w.claimStory(e, id, 3-choice)
			restored := &Entity{Kind: "player"}
			w.applyPlayerData(restored, w.snapshotPlayer(e))
			prev := w.storyState(restored, "")["previous"].(Chapter)
			gift := 0
			if choice == 1 {
				gift = (id - 22) / 4
			}
			if prev.Outcome != opt.Ending || restored.Gold != ch.Gold || bagCount(restored, opt.Item) != opt.Amount+gift {
				t.Fatal("wrong branch reward or recap", id, choice)
			}
			if id != 30 {
				base := &w.content.Story[id]
				active, other := base, base.Alternate
				if choice == 2 {
					active, other = other, active
				}
				w.mapID = active.Map
				w.storyEvent(restored, "kill", other.Target)
				if w.chapter(restored) != active || restored.story.Count != 0 {
					t.Fatal("wrong route", id, choice)
				}
				for range active.Goal {
					w.storyEvent(restored, "kill", active.Target)
				}
				w.claimStory(restored, id+1, 0)
				if w.storyState(restored, "")["previous"].(Chapter).Title != active.Title {
					t.Fatal("lost route recap")
				}
			}
		}
	}
}
func TestStoryScene(t *testing.T) {
	w := codexWorld(t)
	e := &Entity{Kind: "player", AccountID: 1, Class: 1, Level: 1}
	w.settleScene(e, 1)
	e.story.Completed = 20
	w.settleScene(e, 22)
	w.players = failingBagStore{}
	w.settleScene(e, 21)
	if e.story.ScenePaid || e.Gold != 0 || e.ach.Earned != 0 {
		t.Fatal("invalid or failed settlement")
	}
	w.players = nil
	w.settleScene(e, 21)
	restored := &Entity{Kind: "player"}
	w.applyPlayerData(restored, w.snapshotPlayer(e))
	w.settleScene(restored, 21)
	w.claimStory(restored, 21, 0)
	if restored.Gold != 550 || !restored.story.ScenePaid || restored.story.Completed != 20 || restored.story.Count != 0 {
		t.Fatal("replay or objective bypass", restored.story, restored.Gold)
	}
	restored.story.Count = 1
	w.claimStory(restored, 21, 0)
	if restored.story.ScenePaid {
		t.Fatal("scene flag carried over")
	}
	w.settleScene(restored, 21)
	w.settleScene(restored, 22)
	if restored.Gold != 550+5500+620 {
		t.Fatal(restored.Gold)
	}
}

func TestStoryEndings(t *testing.T) {
	w := codexWorld(t)
	seen := map[string]bool{}
	for route := 0; route < 8; route++ {
		e := &Entity{Kind: "player", Class: 1, Level: 1}
		var expected [2]int
		for step, id := range []int{22, 26, 30} {
			e.story.Completed = id - 1
			e.story.Count = 1
			i := (route >> step) & 1
			opt := w.storyState(e, "")["chapter"].(*Chapter).Choices[i]
			if opt.Gift != expected[i] || opt.Friend != storyFriends[i] {
				t.Fatal("wrong preview", opt)
			}
			before := bagCount(e, opt.Item)
			w.claimStory(e, id, i+1)
			w.claimStory(e, id, 2-i)
			expected[i]++
			if storyBonds(e.story) != expected || bagCount(e, opt.Item) != before+opt.Amount+opt.Gift {
				t.Fatal("wrong gift", route, id)
			}
			if id == 30 {
				end := w.storyState(e, "")["ending"].(storyEnding)
				if end.Title != opt.Finale || end.Text == "" {
					t.Fatal(end, opt)
				}
				seen[end.Title] = true
			}
		}
	}
	if len(seen) != 6 {
		t.Fatal(seen)
	}
}

func TestStoryPersistence(t *testing.T) {
	w := codexWorld(t)
	e := &Entity{Kind: "player", AccountID: 1, Class: 1, Level: 1}
	w.entities[53] = &Entity{ID: 53, Kind: "npc", TplID: 3, X: 50, Y: 53}
	if w.talkResult(e, 53).OK || e.story.Count != 0 {
		t.Fatal("remote talk credited")
	}
	e.X, e.Y = 50, 55
	if !w.talkResult(e, 53).OK || e.story.Count != 1 {
		t.Fatal("nearby NPC entity did not resolve to story template")
	}
	w.players = failingBagStore{}
	w.claimStory(e, 1, 0)
	if e.Gold != 0 || e.story.Completed != 0 || e.story.Count != 1 {
		t.Fatal("failed save leaked")
	}
	w.players = nil
	w.claimStory(e, 1, 0)
	mob := &Entity{ID: 2, Kind: "monster", TplID: 1}
	w.killMonster(mob, e, time.Now())
	w.killMonster(mob, e, time.Now())
	restored := &Entity{Kind: "player"}
	w.applyPlayerData(restored, w.snapshotPlayer(e))
	w.claimStory(restored, 1, 0)
	if restored.story.Completed != 1 || restored.story.Count != 1 || restored.Gold != e.Gold {
		t.Fatal(restored.story, restored.Gold)
	}
}
