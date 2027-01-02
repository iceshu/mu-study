package game

import (
	"encoding/json"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestJournalBoard(t *testing.T) {
	w, e, now := escortFixture(t)
	j := &e.ach.Journal
	w.journalAction(e, journalRequest{Action: "info"}, now)
	act := func(a string, i int) journalRequest { return journalRequest{a, j.Day, i, j.Jobs[i].Target, j.Rolls} }
	old := act("roll", 1)
	w.journalAction(e, act("accept", 0), now)
	m := &Entity{TplID: j.Jobs[0].Target, SpawnIdx: -1}
	w.journalKill(e, m, now)
	if j.Jobs[0].Count != 0 {
		t.Fatal("event mob")
	}
	m.SpawnIdx = 0
	w.journalKill(e, m, now)
	pinned := j.Jobs[0]
	w.journalAction(e, act("roll", 0), now)
	w.journalAction(e, old, now)
	w.journalAction(e, old, now)
	if j.Rolls != 1 || j.Jobs[1].Target == old.Target || j.Jobs[0] != pinned || pinned.Count != 1 {
		t.Fatal(*j)
	}
	for range 2 {
		w.journalAction(e, act("roll", 2), now)
	}
	if j.Rolls != 2 || j.Jobs[1].Target == j.Jobs[2].Target {
		t.Fatal(*j)
	}
	for range 12 {
		w.journalKill(e, m, now)
	}
	gold := e.Gold
	before := *j
	w.players = failingBagStore{store.NewMemory()}
	w.journalAction(e, act("claim", 0), now)
	if *j != before || e.Gold != gold {
		t.Fatal("failed save published payout")
	}
	w.players = nil
	for range 2 {
		w.journalAction(e, act("claim", 0), now)
	}
	if !j.Jobs[0].Paid || e.Gold != gold+1500+m.TplID*500 {
		t.Fatal(*j, e.Gold)
	}
	w.journalAction(e, act("accept", 1), now.Add(24*time.Hour))
	if j.Rolls != 0 || j.Jobs[0].Paid || j.Jobs[1].Accepted {
		t.Fatal(*j)
	}
}

func TestJournalEscortSecrets(t *testing.T) {
	w, e, now := escortFixture(t)
	j := &e.ach.Journal
	r := &escortRun{tier: 1, cart: &Entity{HP: 90, MaxHP: 100}}
	pay := func(helper bool) {
		t.Helper()
		if msg, ok := w.escortReward(e, r, now, helper); !ok {
			t.Fatal(msg)
		}
	}
	claim := func(i, id int) { w.journalAction(e, journalRequest{"claim", j.Day, i, id, 0}, now) }
	kill := func(id, n int) {
		for range n {
			w.journalKill(e, &Entity{TplID: id}, now)
		}
	}
	pay(true)
	if j.Progress != 0 || j.Secrets[1].Accepted {
		t.Fatal("helper credited")
	}
	pay(false)
	if j.Progress != 1 || !j.Secrets[1].Accepted {
		t.Fatal(*j)
	}
	kill(2, 4)
	claim(3, 0)
	claim(3, 2)
	if j.Leg != 1 || j.Progress != 0 {
		t.Fatal("pre-credit")
	}
	kill(2, 4)
	claim(3, 2)
	pay(false)
	claim(3, 0)
	if j.Leg != 2 || j.Progress != 0 {
		t.Fatal("tier bypass")
	}
	r.tier = 2
	pay(false)
	claim(3, 0)
	if j.Leg != 3 {
		t.Fatal(*j)
	}
	kill(8, 5)
	kill(6, 1)
	kill(8, 2)
	data, err := json.Marshal(w.snapshotPlayer(e).Achievements)
	if err != nil {
		t.Fatal(err)
	}
	var ach store.Achievements
	if err = json.Unmarshal(data, &ach); err != nil || ach.Journal != *j {
		t.Fatal(err, ach.Journal)
	}
	now = now.Add(24 * time.Hour)
	kill(8, 3)
	kill(7, 6)
	gold := e.Gold
	for range 2 {
		claim(4, 8)
		claim(5, 7)
	}
	if j.Leg != 0 || e.Gold != gold+21000 || !j.Secrets[0].Paid || !j.Secrets[1].Paid {
		t.Fatal(*j)
	}
}
