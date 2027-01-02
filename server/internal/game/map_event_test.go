package game

import (
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestMapEventRotation(t *testing.T) {
	w := newLorenciaWorld(t)
	w.Stop()
	w.eventStart = time.Time{}
	now := time.Now()
	w.instance = true
	w.tickMapEvent(now.Add(-secs(3600)))
	if !w.eventStart.IsZero() {
		t.Fatal("instance scheduled")
	}
	w.instance = false
	w.tickMapEvent(now.Add(-secs(60)))
	if w.mapEvent != nil {
		t.Fatal("early")
	}
	w.tickMapEvent(now)
	w.tickMapEvent(now)
	r := w.mapEvent
	if r == nil || r.Kind != "rain" || len(r.targets) != 6 {
		t.Fatal(r)
	}
	hero := &Entity{Kind: "player", AccountID: 7}
	db := &invasionInbox{}
	w.realm = &Realm{mails: db}
	ordinary := w.spawnDrop(34, 78, Item{Count: 2}, now)
	hero.X, hero.Y = ordinary.X, ordinary.Y
	w.tryPickUp(hero, ordinary.ID)
	if r.scores[7] != 0 {
		t.Fatal("ambient pickup")
	}
	for id := range r.targets {
		d := w.drops[id]
		hero.X, hero.Y = d.X, d.Y
		ok, _, _, _, _, _ := w.tryPickUp(hero, id)
		if !ok {
			t.Fatal("pickup")
		}
		w.tryPickUp(hero, id)
		if r.scores[7] >= 3 {
			break
		}
	}
	if hero.Gold != 242 || r.scores[7] != 3 {
		t.Fatal(hero.Gold, r.scores)
	}
	w.tickMapEvent(now.Add(secs(180)))
	w.tickMapEvent(now.Add(secs(181)))
	if w.mapEvent != nil || len(db.drafts) != 1 || db.drafts[0].Attachments[0].Gold != 500 {
		t.Fatal(db.drafts)
	}
	for id := range r.targets {
		if w.drops[id] != nil {
			t.Fatal("gold leaked")
		}
	}
	for i, kind := range []string{"surge", "goblin"} {
		at := now.Add(secs(600 * (i + 1)))
		w.tickMapEvent(at)
		r = w.mapEvent
		if r.Kind != kind || len(r.targets) != []int{6, 1}[i] {
			t.Fatal(r)
		}
		r.credit(hero, -1, 500, at)
		for id := range r.targets {
			m := w.entities[id]
			if m.SpawnIdx != -1 || w.inSafeZone(m.X, m.Y) {
				t.Fatal("bad spawn")
			}
			w.applyDamage(hero, m, 0, min(m.HP-1, 100-r.scores[7]), at, false)
			r.credit(hero, id, 1, r.end)
			if r.scores[7] == 100 {
				r.credit(&Entity{Kind: "player", AccountID: 8}, id, 99, at)
				break
			}
		}
		if r.scores[7] != 100 {
			t.Fatal(r.scores)
		}
		w.tickMapEvent(at.Add(secs(90)))
		if len(r.targets) != []int{12, 1}[i] {
			t.Fatal("missed waves replayed or goblin duplicated")
		}
		w.tickMapEvent(r.end)
		for id := range r.targets {
			if w.entities[id] != nil {
				t.Fatal("monster leaked")
			}
		}
		if len(db.drafts) != i+2 || db.drafts[i+1].AccountID != 7 || db.drafts[i+1].Attachments[0].Gold != r.Reward {
			t.Fatal(db.drafts)
		}
	}
	w.tickMapEvent(now.Add(secs(3600)))
	if w.mapEvent.Kind != "rain" || len(w.mapEvent.scores) != 0 {
		t.Fatal("rotation reset")
	}
}

func TestMapEventBadConfig(t *testing.T) {
	c := loadTestContent(t)
	dir := t.TempDir()
	for _, row := range []string{"kind: rain, interval: 0, count: 1, pile: 1", "kind: surge, interval: 1, count: 999", "kind: goblin, tpl: 1", "kind: invalid"} {
		c.MapEvents = mapEventConfig{}
		data := "every: 120\nduration: 60\nsites: {lorencia: {x: 34, y: 78, surge: 1}}\nrotation: [{goal: 1, reward: 50, " + row + "}]\n"
		if err := os.WriteFile(filepath.Join(dir, "map_events.yaml"), []byte(data), 0600); err != nil {
			t.Fatal(err)
		}
		if c.loadMapEvents(dir) == nil {
			t.Fatal(row)
		}
	}
}
