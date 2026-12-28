package game

import (
	"fmt"
	"slices"
	"testing"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

// Three players, two sides: A+B in a party, C alone. Party chat recipients
// must be only online party members — never the outsider.
func TestPartyChatRecipientsThreePlayers(t *testing.T) {
	r := newTestRealm(t)
	callWorld(t, r.World("lorencia"), func(w *World) error {
		now := time.Now()
		a := socialPlayer(w, "a", 1, classWarrior, 20, 30, 30)
		b := socialPlayer(w, "b", 2, classMage, 20, 31, 30)
		c := socialPlayer(w, "c", 3, classTaoist, 20, 40, 40)
		a.sess = &net.Session{}
		b.sess = &net.Session{}
		c.sess = &net.Session{}

		if w.partyInvite(a, b.ID, now) != msgPartyInvited || w.partyReply(b, a.ID, true, now) != msgOK {
			return fmt.Errorf("a+b party")
		}
		r.parties.report(a, w.mapID)
		r.parties.report(b, w.mapID)
		r.parties.report(c, w.mapID)

		if got := r.parties.chatRecipients(a.AccountID); !slices.Equal(got, []int64{1, 2}) {
			return fmt.Errorf("a party recipients %v want [1 2]", got)
		}
		if got := r.parties.chatRecipients(b.AccountID); !slices.Equal(got, []int64{1, 2}) {
			return fmt.Errorf("b party recipients %v want [1 2]", got)
		}
		if got := r.parties.chatRecipients(c.AccountID); got != nil {
			return fmt.Errorf("outsider recipients %v want nil", got)
		}

		// Outsider party chat is a no-op; member path still lists only the party.
		w.handlePartyChat(c, proto.ChatMsg{
			FromID: c.ID, FromName: c.Name, Channel: "party", Text: "nope",
		})
		if got := r.parties.chatRecipients(c.AccountID); got != nil {
			return fmt.Errorf("outsider still listed: %v", got)
		}
		w.handlePartyChat(a, proto.ChatMsg{
			FromID: a.ID, FromName: a.Name, Channel: "party", Text: "rally",
		})
		if got := r.parties.chatRecipients(a.AccountID); !slices.Equal(got, []int64{1, 2}) {
			return fmt.Errorf("after party chat recipients %v", got)
		}
		if r.parties.sameParty(a.AccountID, c.AccountID) {
			return fmt.Errorf("c should not share a party")
		}
		if !r.parties.sameParty(a.AccountID, b.AccountID) {
			return fmt.Errorf("a and b should share a party")
		}
		return nil
	})
}

// After a three-member party splits (C leaves), A+B remain one party and C is
// the other side — party chat must not include the departed member.
func TestPartyChatAfterSplit(t *testing.T) {
	r := newTestRealm(t)
	callWorld(t, r.World("lorencia"), func(w *World) error {
		now := time.Now()
		a := socialPlayer(w, "a", 11, classWarrior, 20, 30, 30)
		b := socialPlayer(w, "b", 12, classMage, 20, 31, 30)
		c := socialPlayer(w, "c", 13, classTaoist, 20, 32, 30)
		a.sess, b.sess, c.sess = &net.Session{}, &net.Session{}, &net.Session{}
		if w.partyInvite(a, b.ID, now) != msgPartyInvited || w.partyReply(b, a.ID, true, now) != msgOK {
			return fmt.Errorf("a+b")
		}
		if w.partyInvite(a, c.ID, now) != msgPartyInvited || w.partyReply(c, a.ID, true, now) != msgOK {
			return fmt.Errorf("c joins")
		}
		r.parties.report(a, w.mapID)
		r.parties.report(b, w.mapID)
		r.parties.report(c, w.mapID)
		if got := r.parties.chatRecipients(a.AccountID); !slices.Equal(got, []int64{11, 12, 13}) {
			return fmt.Errorf("trio %v", got)
		}
		r.parties.leave(c.AccountID)
		r.parties.report(a, w.mapID)
		r.parties.report(b, w.mapID)
		if got := r.parties.chatRecipients(a.AccountID); !slices.Equal(got, []int64{11, 12}) {
			return fmt.Errorf("after leave ab %v", got)
		}
		if got := r.parties.chatRecipients(c.AccountID); got != nil {
			return fmt.Errorf("c after leave %v", got)
		}
		return nil
	})
}
