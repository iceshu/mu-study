package game

import (
	"fmt"
	"mirserver/internal/proto"
	"testing"
	"time"
)

func TestAFKSessionReport(t *testing.T) {
	w := newCombatWorld(t)
	content := loadTestContent(t)
	callWorld(t, w, func(w *World) error {
		w.content = content
		e := &Entity{ID: 1}
		initPlayer(e)
		now := time.Unix(100, 0)
		w.grantExp(e, 1)
		w.afkAction(e, "start", now)
		w.grantExp(e, 500)
		w.afkAction(e, "start", now.Add(time.Second))
		w.drops[1] = &Drop{Count: 42}
		w.drops[2] = &Drop{TplID: 101, Count: 3}
		for _, id := range []int64{1, 2, 2} {
			w.tryPickUp(e, id)
		}
		mob := &Entity{ID: 2, Kind: "monster", SpawnIdx: -1}
		for i := 0; i < 2; i++ {
			w.killMonster(mob, e, now)
			w.killPlayer(e, mob, now)
		}
		state := w.afkAction(e, "stop", now.Add(90*time.Second))
		want := proto.AFKReport{XP: 500, Gold: 42, Drops: 3, Kills: 1, Deaths: 1, Seconds: 90, End: 190}
		if len(state.History) != 1 || state.History[0] != want || !e.dirty || e.afk != nil {
			return fmt.Errorf("report: %+v", state)
		}
		if len(w.afkAction(e, "stop", now).History) != 0 {
			return fmt.Errorf("duplicate stop")
		}
		restored := &Entity{}
		w.applyPlayerData(restored, w.snapshotPlayer(e))
		if h := w.afkAction(restored, "history", now).History; len(h) != 1 || h[0] != want || restored.afk != nil {
			return fmt.Errorf("restored: %+v", h)
		}
		return nil
	})
}

func TestAFKHistoryCap(t *testing.T) {
	w := &World{content: &Content{AFKHistory: 2}}
	e := &Entity{}
	for i := 1; i <= 4; i++ {
		now := time.Unix(int64(i), 0)
		w.afkAction(e, "start", now)
		w.afkAction(e, "stop", now)
	}
	h := w.afkAction(e, "history", time.Now()).History
	if len(h) != 2 || h[0].End != 4 || h[1].End != 3 {
		t.Fatalf("history: %+v", h)
	}
}
