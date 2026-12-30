package game

import (
	"fmt"
	"testing"
	"time"

	"mirserver/internal/net"
)

func TestFollow(t *testing.T) {
	r := newTestRealm(t)
	callWorld(t, r.World("lorencia"), func(w *World) error {
		now := time.Now()
		a := socialPlayer(w, "leader", 1, classWarrior, 50, 51, 55)
		b := socialPlayer(w, "member", 2, classMage, 50, 50, 55)
		sess := &net.Session{}
		w.bySession[sess.ID()] = b.ID
		w.content = &Content{}
		if err := w.content.loadFollow(moduleRoot(t) + "/configs/follow.yaml"); err != nil {
			return err
		}
		if w.content.Follow.Distance != 2 {
			return fmt.Errorf("follow config not loaded")
		}
		w.setFollow(b, true, now)
		if b.followID != 0 {
			return fmt.Errorf("solo follow")
		}
		if w.partyInvite(a, b.ID, now) != msgPartyInvited || w.partyReply(b, a.ID, true, now) != msgOK {
			return fmt.Errorf("party setup")
		}
		w.setFollow(a, true, now)
		w.setFollow(b, true, now)
		if a.followID != 0 || b.followID != a.ID || len(b.Path) != 0 {
			return fmt.Errorf("leader or close-range state")
		}
		a.X = 57
		w.blockers = map[Point]bool{{X: 51, Y: 55}: true}
		w.tickMove(.05)
		if len(b.Path) == 0 || b.Path[0].X != 50 || b.Speed != b.walkSpeed() {
			return fmt.Errorf("invalid detour %v", b.Path)
		}
		for range 100 {
			w.tickMove(.05)
		}
		if chebyshevXY(a.X, a.Y, b.X, b.Y) != 2 || b.followID != a.ID {
			return fmt.Errorf("failed to settle at distance: %d,%d", b.X, b.Y)
		}
		a.X = 50
		w.tickMove(.05)
		if len(b.Path) == 0 {
			return fmt.Errorf("did not resume")
		}
		w.setFollow(b, false, now)
		if b.followID != 0 || len(b.Path) != 0 {
			return fmt.Errorf("toggle off")
		}
		w.setFollow(b, true, now)
		w.handleMove(sess, 1, []Point{{X: b.X, Y: b.Y}})
		if b.followID != 0 || len(b.Path) != 1 {
			return fmt.Errorf("manual movement must replace follow")
		}
		w.setFollow(b, true, now)
		w.tryAttack(b, -1, 0, now)
		if b.followID != 0 || len(b.Path) != 0 {
			return fmt.Errorf("attack attempt did not stop follow")
		}
		w.setFollow(b, true, now)
		w.applyDamage(a, b, 0, 1, now, false)
		if b.followID != 0 || len(b.Path) != 0 {
			return fmt.Errorf("incoming damage did not stop follow")
		}
		w.setFollow(b, true, now)
		if b.followID != 0 {
			return fmt.Errorf("in-combat start")
		}
		b.LastCombatAt = now.Add(-5 * time.Second)
		w.setFollow(b, true, now)
		if b.followID == 0 {
			return fmt.Errorf("failed to resume after combat")
		}
		a.X = 90
		w.tickMove(.05)
		if b.followID != 0 {
			return fmt.Errorf("leash")
		}
		a.X = 50
		w.setFollow(b, true, now)
		r.parties.leave(a.AccountID)
		w.tickMove(.05)
		if b.followID != 0 || len(b.Path) > 0 {
			return fmt.Errorf("party dissolved")
		}
		return nil
	})
}
