package game

import (
	"context"
	"fmt"
	"mirserver/internal/proto"
	"testing"
	"time"
)

func TestDirectLFG(t *testing.T) {
	for _, activity := range []string{"组队副本", "世界首领"} {
		w, a, b := lfgWorld(t)
		now := time.Now()
		s := w.handleLFG(a, proto.LFGReq{Action: "post", Activity: activity, MinLevel: 25}, now)
		join := proto.LFGReq{Action: "join", ID: s.Rows[0].ID, Direct: true}
		b.Level = 24
		if w.handleLFG(b, join, now).OK {
			t.Fatal("level bypass")
		}
		b.Level = 25
		if s = w.handleLFG(b, join, now); !s.OK || s.Rows[0].Count != 2 || !w.realm.parties.sameParty(a.AccountID, b.AccountID) {
			t.Fatal(s)
		}
		if len(w.realm.parties.invites) > 0 || w.handleLFG(b, join, now).OK {
			t.Fatal("stale invite or duplicate join")
		}
	}
}

func TestRecruitBoard(t *testing.T) {
	r, db := newGuildTestRealm(t, GuildConfig{MaxMembers: 2, CreateLevel: 1})
	callWorld(t, r.World("lorencia"), func(w *World) error {
		a := socialPlayer(w, "alice", 1, classWarrior, 20, 20, 20)
		b := socialPlayer(w, "bob", 2, classMage, 20, 60, 60)
		if ok, msg, _ := w.guildCreate(a, "星辰"); !ok {
			return fmt.Errorf("create: %s", msg)
		}
		m, err := db.GetMember(context.Background(), a.AccountID)
		if err != nil {
			return err
		}
		id := m.GuildID
		now := time.Now()
		if w.recruitAction(b, "open", id, now) == msgOK || w.recruitAction(b, "join", id, now) == msgOK {
			return fmt.Errorf("unauthorized")
		}
		if w.recruitAction(a, "open", id, now) != msgOK || len(w.recruitBoard(b, now)) != 1 {
			return fmt.Errorf("missing ad")
		}
		if w.recruitAction(b, "join", id, now.Add(5*time.Minute)) == msgOK {
			return fmt.Errorf("expired")
		}
		w.recruitAction(a, "open", id, now)
		w.recruitAction(a, "close", id, now)
		if len(w.recruitBoard(b, now)) != 0 {
			return fmt.Errorf("closed")
		}
		w.recruitAction(a, "open", id, now)
		if msg := w.recruitAction(b, "join", id, now); msg != msgOK || len(w.recruitBoard(b, now)) != 0 {
			return fmt.Errorf("join/full: %s", msg)
		}
		return nil
	})
}

func TestQuickFriendInvite(t *testing.T) {
	f, _ := friendFixture(t, 2)
	w, a, b := lfgWorld(t)
	w.realm.friends = f
	a.AccountID, a.Name = 1, "user1"
	b.AccountID, b.Name = 2, "user2"
	if w.inviteFriend(a, b.Name) == "已邀请「user2」组队" {
		t.Fatal("stranger")
	}
	now := time.Now()
	f.action(1, "request", b.Name, "", now)
	f.action(2, "accept", a.Name, "", now)
	if msg := w.inviteFriend(a, b.Name); w.partyReply(b, a.ID, true, time.Now()) != msgOK {
		t.Fatal(msg)
	}
}
