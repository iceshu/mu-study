package game

import (
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestTalentPaths(t *testing.T) {
	w, e := salvageFixture(t)
	initPlayer(e)
	now := time.Now()
	ask := func(node, cost int, want bool) {
		t.Helper()
		q := proto.TalentAction{Class: e.Class, Revision: e.TalentRevision, Node: node, Cost: cost}
		res := w.skillRequest(e, proto.LearnSkillReq{SkillID: -1, Talent: &q}, now)
		if res.OK != want {
			t.Fatalf("%+v: %+v", q, res)
		}
	}
	e.Level = 4
	ask(1, 0, false)
	e.Level = 5
	ask(2, 0, false)
	ask(1, 0, true)
	ask(1, 0, false)
	e.Level = 100
	if w.changeTalent(e, proto.TalentAction{Class: 1, Revision: 0, Node: 1}, now) == msgOK || w.changeTalent(e, proto.TalentAction{Class: 2, Revision: 1, Node: 1}, now) == msgOK {
		t.Fatal("replay or wrong class")
	}
	e.Dead = true
	ask(1, 0, false)
	e.Dead = false
	e.LastCombatAt = now
	ask(1, 0, false)
	now = now.Add(5 * time.Second)
	ask(0, 0, false)
	ask(7, 0, false)
	ask(1, 0, true)
	ask(1, 0, true)
	ask(1, 0, false)
	e.Gold = 6000
	ask(-1, 1500, true)
	for id := 1; id <= 8; id++ {
		e.Class = id
		e.Gold = 6000
		w.recompute(e, true)
		baseAtk, baseMatk, baseHP := e.Atk, e.Matk, e.MaxHP
		for i, n := range []int{1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6} {
			ask(n, 0, true)
			tree := skillSyncOf(w, e).Talents
			if tree.Available != 11-i || tree.Cost != (i+1)*500 {
				t.Fatal(tree)
			}
			for j, m := range tree.Masteries {
				if m.Locked != (i+1 < 4*(j+1)) {
					t.Fatal(m)
				}
			}
			if id == 1 && i == 3 && e.MaxHP != baseHP+88 {
				t.Fatal("first passive not applied")
			}
		}
		if id == 2 && e.Matk != baseMatk+34 {
			t.Fatal("mage mastery")
		}
		if id == 1 && e.Atk != baseAtk+24 {
			t.Fatal("knight mastery")
		}
		ask(6, 0, false)
		saved := &Entity{AccountID: 1, Kind: "player"}
		initPlayer(saved)
		if ok, err := w.loadPlayerInto(saved); !ok || err != nil || saved.Talents != e.Talents || saved.TalentRevision != e.TalentRevision || saved.Gold != 6000 {
			t.Fatalf("reload: %v %v", ok, err)
		}
		ask(-1, 1, false)
		e.Gold = 5999
		ask(-1, 6000, false)
		e.Gold = 6000
		db := w.players
		w.players = failingBagStore{store.NewMemory()}
		ask(-1, 6000, false)
		if e.Gold != 6000 || e.Talents != saved.Talents || e.TalentRevision != saved.TalentRevision {
			t.Fatal("failed reset mutated player")
		}
		w.players = db
		ask(-1, 6000, true)
		if e.Gold != 0 || e.Atk != baseAtk || e.Matk != baseMatk || e.MaxHP != baseHP || talentTree(e).Available != 12 {
			t.Fatal("reset did not remove bonuses")
		}
	}
}
