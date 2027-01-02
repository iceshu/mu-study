package game

import (
	"testing"
	"time"
)

func TestInvasionChainSettlement(t *testing.T) {
	for _, weekend := range []bool{false, true} {
		m, w := timedFixture(t)
		db := &invasionInbox{}
		m.realm.mails = db
		start := time.Date(2026, 1, 4, 23, 58, 0, 0, m.zone) // Sunday; crosses midnight
		mult := 2
		if !weekend {
			start = start.AddDate(0, 0, 1)
			mult = 1
		}
		w.tickInvasion(start.Add(-secs(300)))
		now := start.Add(secs(180))
		w.tickInvasion(now)
		r := w.invasion
		hero := &Entity{Kind: "player", AccountID: 7}
		ambient := w.spawnMonster(60, 50, 74, -1, 0)
		w.killMonster(ambient, nil, now)
		if r.kills != 0 {
			t.Fatal("ambient kill")
		}
		for id := range r.alive {
			e := w.entities[id]
			if e.TplID == 13 {
				r.hit(hero, e, 50, now)
				r.hit(&Entity{Kind: "player", AccountID: 8}, e, 49, now)
			}
			if len(r.alive) == 1 {
				w.tickInvasion(now)
				if r.stage != 0 {
					t.Fatal("advanced before clear")
				}
			}
			w.killMonster(e, nil, now)
		}
		for i, tpl := range []int{18, 60} {
			w.tickInvasion(now)
			w.tickInvasion(now)
			if len(r.alive) != 1 || r.stage != i+1 || len(db.drafts) != 0 {
				t.Fatalf("stage %d: %+v", i, r)
			}
			for id := range r.alive {
				boss := w.entities[id]
				if boss.TplID != tpl || boss.SpawnIdx != -1 {
					t.Fatal(boss)
				}
				if !weekend && tpl == 60 {
					now = start.Add(secs(360))
					break
				}
				w.killMonster(boss, nil, now)
			}
		}
		ids := r.alive
		w.tickInvasion(now)
		w.tickInvasion(now)
		w.finishInvasion()
		for id := range ids {
			if w.entities[id] != nil {
				t.Fatal("timeout leak")
			}
		}
		if len(db.drafts) != 1 || db.drafts[0].AccountID != 7 {
			t.Fatal(db.drafts)
		}
		a := db.drafts[0].Attachments
		if len(a) != 2+mult || a[0].Count != 1 || a[1].TplID != 202 || a[1].Count != mult || a[2].Count != 2*mult || weekend && (a[3].TplID != 203 || a[3].Count != 4) {
			t.Fatal(a)
		}
	}
}

func TestWeekendKillBeforeScheduleTick(t *testing.T) {
	m, w := timedFixture(t)
	sat := time.Date(2026, 1, 2, 16, 0, 0, 0, time.UTC)
	for _, at := range []time.Time{sat, sat.Add(48 * time.Hour)} {
		m.tick(at.Add(-time.Second))
		clear(w.drops)
		w.rollDrops(&Entity{TplID: 110}, nil, at)
		gold := 0
		for _, d := range w.drops {
			if d.TplID == 0 {
				gold += d.Count
			}
		}
		want := 50000
		if at == sat {
			want *= 2
		}
		if gold != want {
			t.Fatalf("%v gold=%d", at, gold)
		}
	}
}
