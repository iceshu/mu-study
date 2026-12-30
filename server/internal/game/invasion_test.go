package game

import (
	"context"
	"testing"
	"time"

	"mirserver/internal/store"
)

type invasionInbox struct {
	mailDB
	drafts []store.MailDraft
}

func (db *invasionInbox) InsertMail(_ context.Context, d store.MailDraft) (store.Mail, error) {
	db.drafts = append(db.drafts, d)
	return store.Mail{}, nil
}

func TestInvasionSchedule(t *testing.T) {
	w := newLorenciaWorld(t)
	w.Stop()
	w.invasion = nil
	now := time.Unix(10000, 0)
	w.instance = true
	w.tickInvasion(now)
	if w.invasion != nil {
		t.Fatal("instance invasion")
	}
	w.instance = false
	w.tickInvasion(now)
	r := w.invasion
	start := now.Add(300 * time.Second)
	w.tickInvasion(start.Add(-time.Millisecond))
	if r.wave != 0 {
		t.Fatal("early spawn")
	}
	for i, count := range []int{6, 14, 24, 25} {
		at := start.Add(secs(i * 60))
		w.tickInvasion(at)
		w.tickInvasion(at)
		if len(r.alive) != count || r.wave != i+1 {
			t.Fatalf("wave %d: %d alive", r.wave, len(r.alive))
		}
	}
	bosses := 0
	ids := r.alive
	for id := range ids {
		m := w.entities[id]
		if w.content.Monsters[m.TplID].Boss {
			bosses++
		}
		if m.SpawnIdx != -1 || w.inSafeZone(m.X, m.Y) {
			t.Fatal("unsafe or respawning")
		}
	}
	if bosses != 1 {
		t.Fatal(bosses)
	}
	w.tickInvasion(start.Add(secs(360)))
	if r.wave != 0 {
		t.Fatal("active after timeout")
	}
	for id := range ids {
		if w.entities[id] != nil {
			t.Fatal("mob leaked")
		}
	}
	w.tickInvasion(start.Add(secs(3600)))
	if r.wave != 1 || r.points != 0 {
		t.Fatal("next cycle")
	}
}

func TestInvasionCreditAndMail(t *testing.T) {
	w := newLorenciaWorld(t)
	w.Stop()
	w.invasion = nil
	now := time.Now()
	w.tickInvasion(now)
	r := w.invasion
	now = r.start
	w.tickInvasion(now)
	hero := &Entity{AccountID: 1, Kind: "player"}
	r.hit(hero, &Entity{ID: -1, HP: 99}, 99, now)
	for id := range r.alive {
		mob := w.entities[id]
		w.applyDamage(hero, mob, 0, 50, now, false)
		r.hit(&Entity{AccountID: 2, Kind: "player"}, mob, 9999, now)
		if r.points != 120 || r.scores[1] != 50 || r.scores[2] != 70 {
			t.Fatal(r.scores)
		}
		break
	}
	db := &invasionInbox{}
	w.realm = &Realm{mails: db}
	r.scores[3] = 49
	r.scores[4] = 500
	r.scores[5] = 1500
	w.tickInvasion(now.Add(secs(360)))
	w.finishInvasion()
	w.tickInvasion(now.Add(secs(361)))
	want := map[int64]int{1: 1, 2: 1, 4: 2, 5: 4}
	for _, d := range db.drafts {
		if len(d.Attachments) != 1 || d.Attachments[0].TplID != 201 || d.Attachments[0].Count != want[d.AccountID] {
			t.Fatalf("unexpected or duplicate mail: %+v", d)
		}
		delete(want, d.AccountID)
	}
	if len(want) > 0 {
		t.Fatal("missing mail", want)
	}
}
