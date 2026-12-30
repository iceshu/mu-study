package game

import (
	"testing"
	"time"

	"mirserver/internal/proto"
)

func lfgWorld(t *testing.T) (*World, *Entity, *Entity) {
	w := &World{realm: &Realm{parties: newPartyBook()}, content: &Content{}, entities: map[int64]*Entity{}}
	if err := w.content.loadLFG("../../configs/lfg.yaml"); err != nil {
		t.Fatal(err)
	}
	for i := int64(1); i <= partyMax+1; i++ {
		w.entities[i] = &Entity{Kind: "player", ID: i, AccountID: 100 + i, Level: 30}
	}
	return w, w.entities[1], w.entities[2]
}
func TestLFGExpiry(t *testing.T) {
	w, a, b := lfgWorld(t)
	now := time.Now()
	post := proto.LFGReq{Action: "post", Activity: "野外练级", MinLevel: 20}
	for _, cancel := range []bool{false, true} {
		s := w.handleLFG(a, post, now)
		if !s.OK || len(s.Rows) != 1 {
			t.Fatal(s)
		}
		join := proto.LFGReq{Action: "join", ID: s.Rows[0].ID}
		end := now.Add(time.Duration(s.Rows[0].Seconds) * time.Second)
		if !w.handleLFG(b, join, end.Add(-time.Second)).OK {
			t.Fatal("join before expiry")
		}
		if cancel {
			end = end.Add(-time.Second)
			w.handleLFG(a, proto.LFGReq{Action: "cancel"}, end)
		}
		if w.partyReply(b, a.ID, true, end) != msgNoInvite {
			t.Fatal("expired invite accepted")
		}
		if s := w.handleLFG(b, join, end); s.OK || len(s.Rows) != 0 {
			t.Fatal(s)
		}
		now = end
	}
}
func TestLFGJoinRules(t *testing.T) {
	w, a, b := lfgWorld(t)
	now := time.Now()
	post := proto.LFGReq{Action: "post", Activity: "组队副本", MinLevel: 31}
	if w.handleLFG(a, post, now).OK {
		t.Fatal("above leader level")
	}
	post.MinLevel = 20
	s := w.handleLFG(a, post, now)
	join := proto.LFGReq{Action: "join", ID: s.Rows[0].ID}
	b.Level = 19
	if w.handleLFG(a, join, now).OK || w.handleLFG(b, join, now).OK {
		t.Fatal("self or low level")
	}
	b.Level = 20
	for i := int64(2); i <= partyMax; i++ {
		m := w.entities[i]
		if !w.handleLFG(m, join, now).OK || w.realm.parties.sameParty(a.AccountID, m.AccountID) || w.partyReply(m, a.ID, true, now) != msgOK {
			t.Fatal("invite flow", i)
		}
		if w.handleLFG(m, post, now).OK || w.handleLFG(m, join, now).OK {
			t.Fatal("member recruited or joined")
		}
	}
	if w.handleLFG(w.entities[partyMax+1], join, now).OK {
		t.Fatal("full party")
	}
}
func TestLFGAutoMatch(t *testing.T) {
	for _, action := range []string{"queue", "post"} {
		w, a, b := lfgWorld(t)
		now := time.Now()
		q := proto.LFGReq{Action: "queue", Activity: "世界首领"}
		if s := w.handleLFG(a, q, now); s.Queue != q.Activity || len(s.Rows) != 0 {
			t.Fatal(s)
		}
		q.Activity = "组队副本"
		if w.handleLFG(b, q, now).Queue == "" {
			t.Fatal("mixed activities")
		}
		q.Activity = "世界首领"
		q.Action = action
		q.MinLevel = 20
		if s := w.handleLFG(b, q, now); !s.OK || s.Queue != "" || len(s.Rows) != 1 {
			t.Fatal(s)
		}
		if action == "post" {
			a, b = b, a
		}
		if w.partyReply(b, a.ID, true, now) != msgOK || !w.realm.parties.sameParty(a.AccountID, b.AccountID) {
			t.Fatal("match failed")
		}
	}
}
