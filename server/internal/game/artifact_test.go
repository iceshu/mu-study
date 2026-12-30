package game

import (
	"mirserver/internal/store"
	"testing"
)

func TestArtifactCombineUpgradeBonus(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	e := &Entity{AccountID: 1, Level: 10, Kind: "player"}
	w.recompute(e, true)
	atk, lo, magic, def := e.Atk, e.DmgMin, e.Matk, e.Def
	a := &w.content.Artifact
	a.Drop = 100
	p := &e.ach.Artifact
	check := func(stars, fragments, active int) {
		t.Helper()
		if p.Stars != stars || p.Fragments != fragments || p.Equipped != (active > 0) || e.Atk != atk+active*a.Attack || e.DmgMin != lo+active*a.Attack || e.Matk != magic+active*a.Attack || e.Def != def+active*a.Defense {
			t.Fatalf("state %+v stats %d/%d/%d/%d", p, e.Atk, e.DmgMin, e.Matk, e.Def)
		}
	}
	combine := artifactRequest{"combine", 0, a.Costs[0]}
	w.forgeArtifact(e, combine)
	w.forgeArtifact(e, artifactRequest{"equip", 0, 0})
	check(0, 0, 0)
	for range a.Costs[0] + a.Costs[1] {
		w.dropArtifact(e)
	}
	w.forgeArtifact(e, artifactRequest{"upgrade", 0, a.Costs[0]})
	w.forgeArtifact(e, artifactRequest{"combine", 0, 1})
	check(0, a.Costs[0]+a.Costs[1], 0)
	w.forgeArtifact(e, combine)
	w.forgeArtifact(e, combine)
	check(1, a.Costs[1], 0)
	w.forgeArtifact(e, artifactRequest{"equip", 1, 0})
	check(1, a.Costs[1], 1)
	upgrade := artifactRequest{"upgrade", 1, a.Costs[1]}
	w.players = failingBagStore{store.NewMemory()}
	w.forgeArtifact(e, upgrade)
	check(1, a.Costs[1], 1)
	w.players = nil
	w.forgeArtifact(e, upgrade)
	w.recompute(e, false)
	check(2, 0, 2)
	if w.snapshotPlayer(e).Achievements.Artifact != *p {
		t.Fatal("snapshot")
	}
	w.forgeArtifact(e, artifactRequest{"unequip", 2, 0})
	check(2, 0, 0)
	for i := 2; i < len(a.Costs); i++ {
		p.Fragments = a.Costs[i]
		w.forgeArtifact(e, artifactRequest{"upgrade", i, a.Costs[i]})
	}
	w.dropArtifact(e)
	w.forgeArtifact(e, artifactRequest{"upgrade", len(a.Costs), 0})
	check(len(a.Costs), 0, 0)
}
