package game

import (
	"context"
	"testing"

	"mirserver/internal/store"
)

func TestAdvancementTrials(t *testing.T) {
	db := store.NewMemory()
	w := &World{content: loadTestContent(t), players: db}
	e := &Entity{ID: 7, AccountID: 7, Kind: "player", Name: "hero", Class: 2, Str: 400, Agi: 400, Ene: 400, Vit: 400}
	if len(w.content.Advancement) != 3 {
		t.Fatal("missing stages")
	}
	for id := range w.content.Classes {
		if w.advanceState(&Entity{Class: id}) == nil {
			t.Fatalf("class %d lacks a trial", id)
		}
	}
	for i, s := range w.content.Advancement {
		tier := i + 1
		e.Level = s.Level - 1
		w.advanceKill(e)
		e.Level++
		w.instance = true
		w.advanceKill(e)
		w.instance = false
		if e.trial.Kills != 0 || w.claimAdvance(e, tier) == "" {
			t.Fatal("premature trial", tier)
		}
		w.advanceKill(e)
		if got := w.snapshotPlayer(e).Advance; got.Kills != 1 || got.Tier != i {
			t.Fatal("partial progress", got)
		}
		for range s.Kills {
			w.advanceKill(e)
		}
		if e.trial.Kills != s.Kills || w.claimAdvance(e, tier+1) == "" {
			t.Fatal("cap or skip", tier)
		}
		e.Level--
		if w.claimAdvance(e, tier) == "" {
			t.Fatal("level recheck")
		}
		e.Level++
		base := *e
		base.trial.Tier = 0
		w.recompute(&base, true)
		w.players = failingBagStore{db}
		if w.claimAdvance(e, tier) == "" || e.trial.Tier != i || e.trial.Kills != s.Kills {
			t.Fatal("failed save consumed trial")
		}
		w.players = db
		if msg := w.claimAdvance(e, tier); msg != "" {
			t.Fatal(msg)
		}
		if w.claimAdvance(e, tier) == "" || e.trial.Kills != 0 || e.Class != 2 {
			t.Fatal("replay or class changed")
		}
		w.recompute(e, false)
		for _, pair := range [][2]int{{base.MaxHP, e.MaxHP}, {base.MaxMP, e.MaxMP}, {base.Atk, e.Atk}, {base.DmgMin, e.DmgMin}, {base.Matk, e.Matk}, {base.Def, e.Def}, {base.Mdef, e.Mdef}} {
			if pair[1] != pair[0]+pair[0]*s.Percent/100 {
				t.Fatal("bonus", tier, pair)
			}
		}
		row, err := db.LoadPlayer(context.Background(), 7)
		if err != nil {
			t.Fatal(err)
		}
		restored := &Entity{AccountID: 7}
		w.applyPlayerData(restored, row)
		a := w.attrSyncOf(restored).Advance
		if a.Tier != tier || a.Badge == "" || w.displayTitle(restored) != a.Badge || restored.MaxHP != e.MaxHP {
			t.Fatal("restore", a)
		}
	}
	w.advanceKill(e)
	if e.trial.Kills != 0 || w.claimAdvance(e, 4) == "" {
		t.Fatal("max")
	}
}
