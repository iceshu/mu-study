package game

import (
	"testing"
	"time"
)

func TestStoryChain(t *testing.T) {
	w := codexWorld(t)
	e := &Entity{Kind: "player", Class: 1, Level: 1}
	total := 0
	if len(w.content.Story) != 20 {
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
		w.claimStory(e, ch.ID+1)
		w.mapID = "elsewhere"
		w.storyEvent(e, ch.Kind, ch.Target)
		w.claimStory(e, ch.ID)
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
			w.claimStory(e, ch.ID)
			if e.story.Count != ch.Goal-1 || e.Gold != total {
				t.Fatal("stale possession accepted")
			}
			e.Inv[0].Count++
			w.refreshStory(e)
		}
		if e.story.Count != ch.Goal {
			t.Fatal(ch, e.story)
		}
		w.claimStory(e, ch.ID)
		w.claimStory(e, ch.ID)
		total += ch.Gold
		if e.Gold != total || e.story.Completed != ch.ID {
			t.Fatal("reward", ch, e.story, e.Gold)
		}
	}
	ending := w.storyState(e, "")
	if ending["previous"].(Chapter).ID != 20 || ending["next"] != nil {
		t.Fatal("wrong epilogue", ending)
	}
	if w.chapter(e) != nil {
		t.Fatal("not finished")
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
	w.claimStory(e, 1)
	if e.Gold != 0 || e.story.Completed != 0 || e.story.Count != 1 {
		t.Fatal("failed save leaked")
	}
	w.players = nil
	w.claimStory(e, 1)
	mob := &Entity{ID: 2, Kind: "monster", TplID: 1}
	w.killMonster(mob, e, time.Now())
	w.killMonster(mob, e, time.Now())
	restored := &Entity{Kind: "player"}
	w.applyPlayerData(restored, w.snapshotPlayer(e))
	w.claimStory(restored, 1)
	if restored.story.Completed != 1 || restored.story.Count != 1 || restored.Gold != e.Gold {
		t.Fatal(restored.story, restored.Gold)
	}
}
