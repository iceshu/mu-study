package game

import (
	"context"
	"fmt"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/store"
)

func mentorFixture(t *testing.T) (*World, *mentorBook) {
	t.Helper()
	c := Content{}
	if err := c.loadMentor("../../configs/mentor.yaml"); err != nil {
		t.Fatal(err)
	}
	db, err := store.OpenSQLite(context.Background(), filepath.Join(t.TempDir(), "mentor.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { db.Close() })
	b, err := newMentorBook(db, c.Mentor)
	if err != nil {
		t.Fatal(err)
	}
	w := &World{realm: &Realm{mentors: b, parties: newPartyBook()}}
	for i, l := range []int{100, 49, 70, 1, 2, 120} {
		name := fmt.Sprintf("hero%d", i+1)
		if _, err := db.Create(context.Background(), name, "test", 1); err != nil {
			t.Fatal(err)
		}
		b.online[int64(i+1)] = mentorLive{name: name, level: l, world: w}
	}
	return w, b
}
func pair(t *testing.T, b *mentorBook, id int64, now time.Time) {
	t.Helper()
	b.action(1, "invite", b.online[id].name, now)
	if msg := b.action(id, "accept", "hero1", now); msg != "" || b.records[id].Teacher != 1 {
		t.Fatal(id, msg)
	}
}
func TestMentorSuggestion(t *testing.T) {
	w, b := mentorFixture(t)
	now := time.Now()
	if b.suggest(2, now, w.blocked) != "hero1" || len(b.invites) != 0 {
		t.Fatal("expected a recommendation without an invite")
	}
	blocked := func(_, k int64) bool { return k == 1 }
	if b.suggest(2, now, blocked) != "hero6" {
		t.Fatal("blocked mentor recommended")
	}
	b.invites[6] = partyInvite{from: 3, at: now}
	if b.suggest(2, now, blocked) != "" {
		t.Fatal("busy mentor recommended")
	}
	pair(t, b, 2, now)
	if b.suggest(2, now.Add(time.Minute), w.blocked) != "" || b.suggest(3, now.Add(time.Minute), w.blocked) != "hero6" {
		t.Fatal("respect existing teachers and prefer free slots")
	}
}

func TestMentorEligibilityAndCap(t *testing.T) {
	_, b := mentorFixture(t)
	now := time.Now()
	for _, tt := range []struct {
		a, p int
		ok   bool
	}{{99, 10, false}, {110, 80, false}, {100, 71, false}, {100, 70, true}, {109, 79, true}} {
		a, p := b.online[1], b.online[2]
		a.level = tt.a
		p.level = tt.p
		b.online[1] = a
		b.online[2] = p
		if (b.eligible(1, 2, now) == "") != tt.ok {
			t.Fatal(tt)
		}
	}
	b.action(1, "invite", "hero5", now)
	for id := int64(2); id <= 4; id++ {
		pair(t, b, id, now)
	}
	if b.action(5, "accept", "hero1", now) == "" || b.records[5].Teacher != 0 || b.eligible(6, 2, now) == "" {
		t.Fatal("cap bypass")
	}
}
func TestMentorBonusAndCooldown(t *testing.T) {
	w, b := mentorFixture(t)
	now := time.Now()
	pair(t, b, 2, now)
	if w.mentorBonus(2) != 0 {
		t.Fatal("without party")
	}
	p := &party{}
	w.realm.parties.byAccount[1] = p
	w.realm.parties.byAccount[2] = p
	if w.mentorBonus(2) != 20 || w.mentorBonus(1) != 0 {
		t.Fatal("party bonus")
	}
	e := &Entity{AccountID: 2, Kind: "player", Level: 49}
	w.grantExp(e, 100)
	if e.Exp != 120 {
		t.Fatalf("party gain = %d", e.Exp)
	}
	a := b.online[1]
	other := a
	other.world = &World{}
	b.online[1] = other
	if w.mentorBonus(2) != 0 {
		t.Fatal("other world")
	}
	b.leave(1)
	if w.mentorBonus(2) != 0 {
		t.Fatal("offline")
	}
	b.action(2, "dissolve", "hero1", now)
	b.online[1] = a
	if b.records[2].Teacher != 0 || b.eligible(6, 2, now) == "" || b.eligible(1, 3, now) == "" || b.eligible(1, 2, now.Add(24*time.Hour)) != "" {
		t.Fatal("cooldown")
	}
}

func TestMentorInviteAndRePair(t *testing.T) {
	_, b := mentorFixture(t)
	now := time.Now()
	b.action(3, "invite", "hero1", now)
	if b.action(1, "accept", "hero3", now.Add(time.Minute)) == "" {
		t.Fatal("expired")
	}
	b.action(3, "invite", "hero1", now)
	if msg := b.action(1, "accept", "hero3", now); msg != "" {
		t.Fatal(msg)
	}
	b.action(1, "dissolve", "hero3", now)
	pair(t, b, 3, now.Add(25*time.Hour))
	for _, id := range []int64{1, 3} {
		m, err := b.db.ListMails(context.Background(), id, 10)
		if err != nil || len(m) != 1 {
			t.Fatal("replayed milestone", m, err)
		}
	}
}

func TestMentorMilestonesOnce(t *testing.T) {
	_, b := mentorFixture(t)
	now := time.Now()
	pair(t, b, 2, now)
	b.leave(1)
	for _, level := range []int{50, 50, 80, 100} {
		p := b.online[2]
		p.level = level
		p.activity = 30
		p.day = "today"
		b.online[2] = p
		if msg := b.progress(b.records[1], b.records[2], false); msg != "" {
			t.Fatal(msg)
		}
	}
	fresh, err := newMentorBook(b.db, b.cfg)
	if err != nil {
		t.Fatal(err)
	}
	if fresh.records[1].Points != 51*5+30 || fresh.records[2].Paid != 100 || fresh.records[2].Teacher != 0 || len(b.pupils[1]) != 0 {
		t.Fatal(fresh.records)
	}
	for _, id := range []int64{1, 2} {
		m, err := b.db.ListMails(context.Background(), id, 10)
		if err != nil || len(m) != 3 || fresh.title(id) == "" {
			t.Fatal(m, err)
		}
	}
}
