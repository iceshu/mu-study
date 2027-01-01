package game

import (
	"math/rand/v2"
	"mirserver/internal/store"
	"testing"
)

func TestDiceRollStreak(t *testing.T) {
	w := &World{content: loadTestContent(t), rnd: rand.New(rand.NewPCG(7, 21))}
	e := &Entity{Gold: 50000}
	seen := map[string]bool{}
	for i := 0; i < 100; i++ {
		e.ach.Dice = store.Dice{Day: "today", Streak: i % 2}
		before := e.Gold
		out := w.playDice(e, diceRequest{"roll", "today", 1, 500}, "today")
		a, b := out["mine"].(int), out["npc"].(int)
		if a < 1 || a > 6 || b < 1 || b > 6 {
			t.Fatal(out)
		}
		streak, delta := i%2, 0
		switch {
		case a > b:
			delta = 500 + streak*100
			if streak > 0 {
				seen["bonus"] = true
			} else {
				seen["win"] = true
			}
			streak++
		case a < b:
			delta, streak = -500, 0
			seen["loss"] = true
		default:
			seen["tie"] = true
		}
		if out["delta"] != delta || e.Gold != before+delta || e.ach.Dice.Streak != streak || e.ach.Dice.Played != 1 {
			t.Fatal(out)
		}
	}
	if len(seen) != 4 {
		t.Fatal(seen)
	}
}

func TestDiceRecent(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	e := &Entity{Gold: 5000}
	var rounds []store.DiceRound
	for i := 1; i <= 4; i++ {
		out := w.playDice(e, diceRequest{"roll", "today", i, 500}, "today")
		rounds = append(rounds, store.DiceRound{Round: i, Mine: out["mine"].(int), NPC: out["npc"].(int), Wager: 500, Delta: out["delta"].(int)})
	}
	info := diceRequest{Action: "info"}
	got := w.playDice(e, info, "today")["recent"].([]store.DiceRound)
	if len(got) != 3 || got[0] != rounds[3] || got[1] != rounds[2] || got[2] != rounds[1] {
		t.Fatal(got)
	}
	if out := w.playDice(e, info, "tomorrow"); len(out["recent"].([]store.DiceRound)) != 0 || out["played"] != 0 {
		t.Fatal(out)
	}
}

func TestDiceWagerReplayResetAndSave(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	e := &Entity{Gold: 500}
	reject := func(q diceRequest) {
		t.Helper()
		gold, p := e.Gold, e.ach.Dice
		out := w.playDice(e, q, "today")
		if out["msg"] == "" || out["mine"] != nil || gold != e.Gold || p != e.ach.Dice {
			t.Fatal(q, out)
		}
	}
	for _, v := range []int{-100, 0, 101, 1000, 10001} {
		reject(diceRequest{"roll", "today", 1, v})
	}
	q := diceRequest{"roll", "today", 1, 100}
	e.ach.Dice = store.Dice{Day: "today", Played: 10, Streak: 3}
	reject(diceRequest{"roll", "today", 11, 100})
	e.ach.Dice.Day = "yesterday"
	reject(diceRequest{"roll", "yesterday", 11, 100})
	e.AccountID = 42
	w.players = failingBagStore{store.NewMemory()}
	reject(q)
	w.players = nil
	if out := w.playDice(e, q, "today"); out["played"] != 1 || e.ach.Dice.Streak > 1 || e.ach.Dice.Day != "today" {
		t.Fatal(out)
	}
	reject(q)
}
