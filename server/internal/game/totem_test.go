package game

import (
	"fmt"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestTotemUpgrade(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	e := &Entity{AccountID: 1, Kind: "player", Gold: 1000}
	q := totemRequest{"collect", 2, 0, 1000}
	w.raiseTotem(e, totemRequest{"upgrade", 2, 0, 1000})
	w.raiseTotem(e, totemRequest{"collect", 2, 0, 1})
	w.players = failingBagStore{store.NewMemory()}
	w.raiseTotem(e, q)
	if e.Gold != 1000 || e.ach.Totems[1] != 0 {
		t.Fatal("invalid or failed collect charged")
	}
	w.players = nil
	w.raiseTotem(e, q)
	q = totemRequest{"upgrade", 2, 1, 2500}
	w.raiseTotem(e, q)
	if e.Gold != 0 || e.ach.Totems[1] != 1 {
		t.Fatal("collect or insufficient funds")
	}
	e.Gold = 50000
	w.raiseTotem(e, q)
	w.raiseTotem(e, q)
	if e.Gold != 47500 || w.snapshotPlayer(e).Achievements.Totems != [3]int{0, 2, 0} {
		t.Fatal("upgrade snapshot or replay")
	}
	for i, cost := range w.content.Totem.Costs[2:] {
		w.raiseTotem(e, totemRequest{"upgrade", 2, i + 2, cost})
	}
	w.raiseTotem(e, totemRequest{"upgrade", 2, 5, 0})
	if e.ach.Totems[1] != 5 || e.Gold != 12500 {
		t.Fatal("level cap")
	}
}

func TestTotemPartyAura(t *testing.T) {
	r := newTestRealm(t)
	content := loadTestContent(t)
	callWorld(t, r.World("lorencia"), func(w *World) error {
		w.content = content
		a := socialPlayer(w, "a", 1, classWarrior, 50, 30, 30)
		b := socialPlayer(w, "b", 2, classMage, 50, 31, 30)
		c := socialPlayer(w, "c", 3, classMage, 50, 32, 30)
		now := time.Now()
		for _, m := range []*Entity{b, c} {
			w.partyInvite(a, m.ID, now)
			w.partyReply(m, a.ID, true, now)
		}
		a.ach.Totems = [3]int{1, 2, 0}
		b.ach.Totems = [3]int{2, 0, 1}
		c.ach.Totems = [3]int{5, 5, 5}
		c.Dead = true
		a.HP, a.MP = 1, 1
		b.HP--
		mob := &Entity{X: 30, Y: 31}
		w.shareExp(a, mob, 100)
		if a.Exp != 58 || b.Exp != 58 || a.HP != 9 || a.MP != 4 || b.HP != b.MaxHP || b.MP != b.MaxMP || c.Exp != 0 {
			return fmt.Errorf("strongest per pole: xp %d/%d hp/mp %d/%d", a.Exp, b.Exp, a.HP, a.MP)
		}
		b.X = 41
		w.shareExp(a, mob, 100)
		if a.Exp != 158 || a.HP != 9 || a.MP != 4 {
			return fmt.Errorf("solo aura leaked")
		}
		return nil
	})
}
