package game

import (
	"fmt"
	"testing"
)

func TestQuestTravelPass(t *testing.T) {
	r := newTestRealm(t)
	c := loadTestContent(t)
	q := c.Quests[258]
	if q.TravelUnlock != "tarkan" || q.Requires != 257 {
		t.Fatal("missing Atlans chain reward")
	}
	// The small test realm has only Lorencia and Newbie.
	q.TravelUnlock = "newbie"
	c.Quests[q.ID] = q
	callWorld(t, r.World("lorencia"), func(w *World) error {
		w.content = c
		e := &Entity{ID: 1}
		initPlayer(e)
		e.Level = q.MinLevel
		e.Gold = c.Travel.Gold
		e.Quests = map[int]*QuestState{257: {Done: true}}
		if !w.acceptQuest(e, q.ID).OK || w.completeQuest(e, q.ID).OK {
			return fmt.Errorf("accept or premature claim")
		}
		o := q.Objectives[0]
		e.Quests[q.ID].Kills[o.TplID] = o.Count
		if res, to := w.travel(e, "newbie", 10000); res.Moved || to != nil {
			return fmt.Errorf("ready but unclaimed pass used")
		}
		// No giver nearby, different map. Only one payout.
		if !w.completeQuest(e, q.ID).OK || w.completeQuest(e, q.ID).OK {
			return fmt.Errorf("remote claim not exactly once")
		}
		restored := &Entity{}
		w.applyPlayerData(restored, w.snapshotPlayer(e))
		list, _ := w.travel(restored, "", 10000)
		if len(list.Points) != 2 || !list.Points[1].Unlocked || restored.codex.Maps["newbie"] {
			return fmt.Errorf("pass should survive login without visit credit: %+v", list)
		}
		gold := restored.Gold
		if res, to := w.travel(restored, "newbie", 10000); !res.Moved || to != r.World("newbie") || restored.Gold != gold-c.Travel.Gold {
			return fmt.Errorf("paid quest travel: %+v", res)
		}
		return nil
	})
}
