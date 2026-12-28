package game

import (
	"encoding/json"
	"strings"
	"testing"
	"time"
)

// TestBuffSyncShield covers X12-SERVER: casting 203 records the skill id,
// AttrSync reports the server remaining ms, the shield still cuts damage,
// and expireShields clears it so the next AttrSync carries "buffs":[].
func TestBuffSyncShield(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		now := time.Unix(1_700_000_000, 0)
		hero := &Entity{ID: w.allocID(), Kind: "player", Class: classMage, Level: 1, X: 50, Y: 55}
		applyClassBase(nil, hero)
		w.recompute(hero, true)
		w.entities[hero.ID] = hero
		w.grid.Add(hero.ID, hero.X, hero.Y)

		if got := w.attrSyncAt(hero, now).Buffs; got == nil || len(got) != 0 {
			t.Errorf("no-shield buffs %+v, want empty non-nil", got)
		}
		raw, _ := json.Marshal(w.attrSyncAt(hero, now))
		if !strings.Contains(string(raw), `"buffs":[]`) {
			t.Errorf("AttrSync json %s lacks buffs:[]", raw)
		}

		hero.MP = hero.MaxMP + 100
		hero.MaxMP = hero.MP
		grantLearned(hero, 203, 1)
		if ok, msg, _, _ := w.tryAttack(hero, 0, 203, now); !ok {
			t.Fatalf("cast 203: %s", msg)
		}
		dur := w.content.Skills[203].DurationMs
		if hero.ShieldSkill != 203 || dur <= 0 {
			t.Fatalf("shield skill %d dur %d", hero.ShieldSkill, dur)
		}
		mid := now.Add(12_345 * time.Millisecond)
		b := w.attrSyncAt(hero, mid).Buffs
		if len(b) != 1 || b[0].SkillID != 203 || b[0].RemainMs != dur-12_345 {
			t.Errorf("buffs at +12.345s %+v, want 203/%d", b, dur-12_345)
		}

		hero.HP, hero.MaxHP = 100, 100
		w.applyDamage(&Entity{Kind: "monster"}, hero, 0, 100, mid, false)
		if hero.HP != 100-100*(100-hero.ShieldPct)/100 {
			t.Errorf("shielded hp %d pct %d", hero.HP, hero.ShieldPct)
		}

		w.expireShields(mid)
		if hero.ShieldSkill != 203 {
			t.Errorf("active shield cleared early")
		}
		end := now.Add(time.Duration(dur)*time.Millisecond + time.Millisecond)
		w.expireShields(end)
		if hero.ShieldSkill != 0 || hero.ShieldPct != 0 || !hero.ShieldUntil.IsZero() {
			t.Errorf("expired shield kept skill=%d pct=%d", hero.ShieldSkill, hero.ShieldPct)
		}
		if b := w.attrSyncAt(hero, end).Buffs; len(b) != 0 {
			t.Errorf("buffs after expiry %+v", b)
		}
		return nil
	})
}
