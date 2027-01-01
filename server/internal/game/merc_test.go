package game

import (
	"sync/atomic"
	"testing"
	"time"
)

func TestMercContract(t *testing.T) {
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	e := &Entity{ID: 1, Kind: "player", Class: 1, Level: 1, X: 32, Y: 32}
	w.recompute(e, true)
	w.entities[1] = e
	y, month, day := time.Now().In(shanghai).Date()
	now := time.Date(y, month, day, 12, 0, 0, 0, shanghai)
	r := w.content.Merc[0]
	action := func(a string, fee int, ok bool) {
		t.Helper()
		before, gold := e.merc, e.Gold
		msg := w.mercAction(e, a, 1, fee, now)
		if (msg == "") != ok || (!ok && (before != e.merc || gold != e.Gold)) || (ok && gold-fee != e.Gold) {
			t.Fatalf("%s fee %d: %s, gold %d -> %d", a, fee, msg, gold, e.Gold)
		}
	}
	offers := w.mercState(e, now).(map[string]any)["hireAttack"].([]int)
	for i, row := range w.content.Merc {
		if offers[i] != row.Attack*110/100 {
			t.Fatalf("incorrect starting assist for tier %d", i+1)
		}
	}
	e.Gold = r.Hire - 1
	action("hire", r.Hire, false)
	e.Gold = 2*r.Hire + r.Wage + r.Revive
	action("hire", 0, false)
	action("hire", r.Hire, true)
	before := e.merc
	preview := w.mercState(e, now).(map[string]any)
	if e.merc != before || preview["attack"] != offers[0] {
		t.Fatal("hire preview mismatch or mutation")
	}
	action("hire", r.Hire, false)
	action("wage", r.Wage, false)
	if w.snapshots([]int64{1})[0].MercTier != 1 {
		t.Fatal("missing AOI tier")
	}
	mob := &Entity{ID: 2, Kind: "monster", HP: 10000, MaxHP: 10000, X: 33, Y: 32}
	if w.mercAssist(e, e, now) != 0 {
		t.Fatal("PvP assist")
	}
	w.rnd = alwaysLow
	// Isolate the assist delta: physicalDamage rolls independently of w.rnd.
	e.DmgMin = e.Atk
	w.strike(e, mob, SkillTpl{}, 1, now)
	first := mob.MaxHP - mob.HP
	w.strike(e, mob, SkillTpl{}, 1, now)
	second := mob.MaxHP - mob.HP - first
	if first-second != w.mercAttack(e.merc) || second <= 0 {
		t.Fatalf("assisted strike %d vs normal %d", first, second)
	}
	for i := 1; i < 10; i++ {
		now = now.Add(2 * time.Second)
		if w.mercAssist(e, mob, now) <= 0 || w.mercAssist(e, mob, now) != 0 {
			t.Fatal("assist / cooldown")
		}
	}
	if e.merc.Level != 2 || e.merc.Loyalty != 52 || preview["nextAttack"] != w.mercAttack(e.merc) {
		t.Fatal(e.merc)
	}
	now = now.AddDate(0, 0, 1)
	w.tickMerc(now)
	if w.mercAssist(e, mob, now) != 0 {
		t.Fatal("unpaid assist")
	}
	action("wage", 0, false)
	action("wage", r.Wage, true)
	action("wage", r.Wage, false)
	if e.merc.Loyalty != 62 || w.activeMerc(e, now) != 1 {
		t.Fatal("renewal")
	}
	w.fallMerc(e, now)
	if w.mercAssist(e, mob, now) != 0 || e.merc.Loyalty != 47 {
		t.Fatal("fallen")
	}
	var restored Entity
	w.applyPlayerData(&restored, w.snapshotPlayer(e))
	if restored.merc != e.merc {
		t.Fatal("save")
	}
	action("revive", r.Revive, true)
	action("revive", r.Revive, false)
	if w.activeMerc(e, now) != 1 {
		t.Fatal("revive")
	}
	action("dismiss", 0, true)
	action("dismiss", 0, false)
	if e.merc.Tier != 0 || w.mercAssist(e, mob, now) != 0 {
		t.Fatal("dismiss")
	}
}
