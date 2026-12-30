package game

import (
	"fmt"
	"testing"
	"time"

	"mirserver/internal/net"
)

func TestCampfireExp(t *testing.T) {
	r := newTestRealm(t)
	content := loadTestContent(t)
	if content.Campfire.Cap == 0 {
		t.Fatal("missing campfire rules")
	}
	content.Campfire = campfireConfig{Range: 5, Seconds: 10, Exp: 60, Cap: 95}
	callWorld(t, r.World("lorencia"), func(w *World) error {
		w.content = content
		a := socialPlayer(w, "a", 1, classWarrior, 50, 30, 30)
		b := socialPlayer(w, "b", 2, classMage, 50, 31, 30)
		a.sess, b.sess = &net.Session{}, &net.Session{}
		start := time.Date(2026, 4, 1, 23, 55, 0, 0, shanghai)
		tick := func(s int) { w.tickCampfire(start.Add(time.Duration(s) * time.Second)) }
		tick(0)
		tick(10)
		w.partyInvite(a, b.ID, start)
		w.partyReply(b, a.ID, true, start)
		tick(11)
		tick(20)
		b.LastCombatAt = start.Add(21 * time.Second)
		tick(21)
		tick(26)
		b.X = 36
		tick(36)
		b.X = 35
		tick(37)
		b.Dead = true
		tick(47)
		b.Dead = false
		tick(48)
		b.lastMoveReq = start.Add(57 * time.Second)
		tick(58)
		tick(59)
		tick(68)
		if a.Exp != 0 || b.Exp != 0 {
			return fmt.Errorf("interrupted rest paid XP")
		}
		tick(69)
		if a.Exp != 60 || b.Exp != 60 || a.fire.status.Nearby != 1 {
			return fmt.Errorf("first tick: %d/%d", a.Exp, b.Exp)
		}
		tick(79)
		tick(89)
		if a.Exp != 95 || b.Exp != 95 || w.snapshotPlayer(a).Achievements.Campfire.Exp != 95 {
			return fmt.Errorf("cap not persisted")
		}
		tick(300)
		tick(310)
		if a.Exp != 155 || b.Exp != 155 || a.ach.Campfire.Exp != 60 {
			return fmt.Errorf("midnight reset failed")
		}
		b.sess = nil
		tick(320)
		if a.Exp != 155 || b.Exp != 155 || a.fire.status.Nearby != 0 {
			return fmt.Errorf("offline party member counted")
		}
		r.parties.leave(2)
		tick(330)
		if a.Exp != 155 || a.fire.status.Cap != 0 {
			return fmt.Errorf("paid after leave")
		}
		return nil
	})
}
