package game

import (
	"fmt"
	"testing"
)

func TestTravelVisitPaymentCooldown(t *testing.T) {
	r := newTestRealm(t)
	content := loadTestContent(t)
	callWorld(t, r.World("lorencia"), func(w *World) error {
		w.content = content
		x, y := w.terrain.Spawn()
		w.safe = [][4]int{{x, y, x, y}}
		e := &Entity{ID: 1}
		initPlayer(e)
		e.visit("lorencia")
		fee := content.Travel.Gold
		e.Gold = fee * 2
		const now = 10000
		list, _ := w.travel(e, "", now)
		if fee <= 0 || len(list.Points) != 2 || !list.Points[0].Current || !list.Points[0].Unlocked || list.Points[1].Unlocked {
			return fmt.Errorf("list %+v", list)
		}
		if !list.Points[0].SpawnSafe || list.Points[1].SpawnSafe {
			return fmt.Errorf("arrival safety: %+v", list.Points)
		}
		for _, id := range []string{"bogus", "arena", "lorencia", "newbie"} {
			if res, to := w.travel(e, id, now); to != nil || res.Msg == "" || e.Gold != fee*2 || e.travelReadyMS != 0 {
				return fmt.Errorf("invalid %s: %+v", id, res)
			}
		}
		e.visit("newbie")
		e.Gold = fee - 1
		if res, to := w.travel(e, "newbie", now); to != nil || res.Msg != msgNotEnoughGold || e.Gold != fee-1 {
			return fmt.Errorf("gold: %+v", res)
		}
		e.Gold = fee * 2
		res, to := w.travel(e, "newbie", now)
		if !res.Moved || to != r.World("newbie") || e.Gold != fee {
			return fmt.Errorf("payment: %+v", res)
		}
		restored := &Entity{}
		w.applyPlayerData(restored, w.snapshotPlayer(e))
		ready := int64(now + content.Travel.CooldownSec*1000)
		if res, to = w.travel(restored, "newbie", ready-1); to != nil || res.Remaining != 1 || restored.Gold != fee {
			return fmt.Errorf("cooldown: %+v", res)
		}
		if res, to = w.travel(restored, "newbie", ready); to == nil || restored.Gold != 0 {
			return fmt.Errorf("expiry: %+v", res)
		}
		return nil
	})
}
