package game

import (
	"fmt"
	"testing"
	"time"
)

func TestEmoteRateAndFilter(t *testing.T) {
	c, err := LoadEmotes("../../configs/emote.yaml")
	if err != nil {
		t.Fatal(err)
	}
	if !c.allowed("你好") || c.allowed("arbitrary") || !c.blocked("买金币私售吗") || !c.blocked("www.SpamLink.net") || c.blocked("集合") {
		t.Fatal("wheel or filter")
	}
	e := new(Entity)
	now := time.Now()
	if !e.acceptChat(c.Wheel[0], now) || e.acceptChat(c.Wheel[1], now.Add(999*time.Millisecond)) || !e.acceptChat(c.Wheel[2], now.Add(time.Second)) {
		t.Fatal("emote must share one-second chat throttle")
	}
}
func TestEmoteScopeAndSlots(t *testing.T) {
	r := newTestRealm(t)
	callWorld(t, r.World("lorencia"), func(w *World) error {
		a := socialPlayer(w, "A", 1, classWarrior, 20, 20, 20)
		b := socialPlayer(w, "B", 2, classWarrior, 20, 21, 20)
		socialPlayer(w, "C", 3, classWarrior, 20, 110, 110)
		got := w.emoteRecipients(a)
		if len(got) != 2 || got[0] != a || got[1] != b {
			return fmt.Errorf("expected sender + nearby only, got %v", got)
		}
		a.QuickPhrases[2] = "等我一下"
		data := w.snapshotPlayer(a)
		a.QuickPhrases = [3]string{}
		w.applyPlayerData(a, data)
		if a.QuickPhrases[2] != "等我一下" {
			return fmt.Errorf("lost character phrase")
		}
		return nil
	})
}
