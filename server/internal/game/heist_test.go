package game

import (
	"mirserver/internal/store"
	"testing"
	"time"
)

func TestHeistChoicesLootAndAttempts(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	c := &w.content.Heist
	if c.Daily != 2 || c.Loot[2] != 2400 {
		t.Fatal(c)
	}
	c.Chance = []int{100, 100, 100}
	e := &Entity{}
	now := time.Date(2027, 1, 2, 12, 0, 0, 0, shanghai)
	play := func(a string, n, s int) map[string]any { return w.heist(e, heistRequest{a, dailyDate(now), n, s}, now) }
	run := func(n, risk, tier, gain, bonus int) {
		t.Helper()
		before := e.Gold
		play("start", n, 0)
		var out map[string]any
		for i := 1; i <= 3; i++ {
			a := "bypass"
			if i <= risk {
				a = "disarm"
			}
			out = play(a, n+1, i)
		}
		if out["tier"] != tier || out["gain"] != gain || out["bonus"] != bonus || e.Gold != before+gain || out["step"] != 0 {
			t.Fatal(out)
		}
		if play("disarm", n+1, 3)["msg"] == "" || e.Gold != before+gain {
			t.Fatal("duplicate payout")
		}
	}
	run(0, 0, 1, 600, 300)
	run(1, 1, 2, 1500, 600)
	if play("start", 2, 0)["msg"] == "" || e.ach.Heist.Played != 2 {
		t.Fatal("daily cap")
	}
	now = now.AddDate(0, 0, 1)
	run(0, 3, 3, 3900, 1500)
	run(1, 3, 3, 2400, 0)
	now = now.AddDate(0, 0, 1)
	run(0, 3, 3, 4800, 2400)
}

func TestHeistTrapReplayAndRollback(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	w.content.Heist.Chance = []int{0, 0, 0}
	now := time.Now()
	day := dailyDate(now)
	e := &Entity{AccountID: 42}
	start := heistRequest{"start", day, 0, 0}
	w.heist(e, start, now)
	before := e.ach.Heist
	for _, q := range []heistRequest{start, {"start", day, 1, 1}, {"disarm", day, 1, 3}, {"loot", day, 1, 1}, {"bypass", "old", 1, 1}} {
		if out := w.heist(e, q, now); out["msg"] == "" || e.ach.Heist != before {
			t.Fatal(out)
		}
	}
	w.heist(e, heistRequest{"disarm", day, 1, 1}, now)
	if e.ach.Heist.Score != 0 || e.ach.Heist.Step != 2 {
		t.Fatal(e.ach.Heist)
	}
	w.heist(e, heistRequest{"bypass", day, 1, 2}, now)
	before = e.ach.Heist
	w.players = failingBagStore{store.NewMemory()}
	out := w.heist(e, heistRequest{"disarm", day, 1, 3}, now)
	if out["gain"] != nil || e.Gold != 0 || e.ach.Heist != before {
		t.Fatal(out)
	}
	out = w.heist(e, heistRequest{Action: "info"}, now.AddDate(0, 0, 1))
	if out["step"] != 0 || out["played"] != 0 {
		t.Fatal(out)
	}
}
