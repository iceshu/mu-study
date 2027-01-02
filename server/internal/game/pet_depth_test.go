package game

import (
	"encoding/json"
	"sync/atomic"
	"testing"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/store"
)

func petFixture(t *testing.T) (*World, *Entity, time.Time) {
	t.Helper()
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	e := &Entity{ID: 1, Kind: "player", Class: 1, Level: 60, Name: "keeper", sess: &net.Session{}}
	w.entities[e.ID] = e
	w.bySession[e.sess.ID()] = e.ID
	w.recompute(e, true)
	return w, e, time.Unix(1800000000, 0)
}

func TestPetHealAuthority(t *testing.T) {
	w, e, now := petFixture(t)
	p := &e.sprites.Pets
	e.HP = 1
	cast := func(id int, at time.Time, ok bool) {
		t.Helper()
		before, hp := *p, e.HP
		msg := w.spriteActionAt(e, spriteRequest{Action: "pet_heal", ID: id}, at)
		if (msg == "") != ok || !ok && (*p != before || hp != e.HP) {
			t.Fatalf("cast %d: %q, hp %d, pets %+v", id, msg, e.HP, p)
		}
	}
	cast(0, now, false)
	cast(5, now, false)
	p.Active = 1
	cast(1, now, false)
	p.Levels = [4]int{4, 1}
	w.recompute(e, false) // Crossing level 4 also increases max HP.
	cast(2, now, false)
	e.PetrifiedUntil = now.Add(time.Second)
	cast(1, now, false)
	e.PetrifiedUntil = time.Time{}
	e.Dead = true
	cast(1, now, false)
	e.Dead = false
	e.HP = e.MaxHP
	cast(1, now, false)
	e.HP = 1
	maxHP := e.MaxHP
	cast(1, now, true)
	if want := 1 + maxHP*18/100; e.HP != want {
		t.Fatalf("stage 1 heal: HP %d, want %d (max %d)", e.HP, want, maxHP)
	}
	ready := now.Add(30 * time.Second)
	state := w.petState(e, now.Add(1250*time.Millisecond))
	if p.HealReadyAt != ready.UnixMilli() || state["serverNowMs"] != ready.UnixMilli()-28750 {
		t.Fatalf("wrong server clock or deadline: %+v", state)
	}
	if msg := w.spriteActionAt(e, spriteRequest{Action: "pet_follow", ID: 2}, now); msg != "" {
		t.Fatal(msg)
	}
	var restored Entity
	w.applyPlayerData(&restored, w.snapshotPlayer(e))
	if restored.sprites.Pets.HealReadyAt != ready.UnixMilli() {
		t.Fatal("lost cooldown")
	}
	cast(2, ready.Add(-time.Millisecond), false)
	e.HP = e.MaxHP - 1
	cast(2, ready, true)
	if e.HP != e.MaxHP {
		t.Fatal("overheal")
	}
}

func TestPetStagePower(t *testing.T) {
	w, e, now := petFixture(t)
	base, magic := e.Atk, e.Matk
	e.sprites.Pets = store.Pets{Active: 1, Levels: [4]int{1, 10}}
	e.Gold = 36000
	for i, atk := range []int{0, 3, 7, 12} {
		if i > 0 {
			q := spriteRequest{Action: "pet_feed_gate", ID: 1, Level: e.sprites.Pets.Levels[0], Fee: []int{0, 4800, 12000, 19200}[i]}
			if msg := w.spriteActionAt(e, q, now); msg != "" {
				t.Fatal(msg)
			}
		}
		if w.petState(e, now)["stage"] != i || e.Atk != base+atk || e.Matk != magic+atk {
			t.Fatalf("stage %d atk %d magic %d", i, e.Atk-base, e.Matk-magic)
		}
	}
	if msg := w.spriteActionAt(e, spriteRequest{Action: "pet_rest", ID: 1}, now); msg != "" || e.Atk != base || e.Matk != magic {
		t.Fatal("rest must remove only follower power")
	}
}

func TestPetAutoLoot(t *testing.T) {
	w, e, now := petFixture(t)
	if err := json.Unmarshal([]byte(`{"levels":[1,1,0,0],"active":1}`), &e.sprites.Pets); err != nil || e.sprites.Pets.AutoLoot || e.sprites.Pets.HealReadyAt != 0 {
		t.Fatal("legacy defaults")
	}
	act := func(action string, id int) string {
		return w.spriteActionAt(e, spriteRequest{Action: action, ID: id}, now)
	}
	w.drops = map[int64]*Drop{1: {ID: 1, X: 1, Count: 17, Expire: now.Add(time.Minute)}, 2: {ID: 2, X: 3, Count: 20, Expire: now.Add(time.Minute)}}
	if act("pet_loot_on", 2) == "" {
		t.Fatal("inactive")
	}
	w.tickPetLoot(now)
	if e.Gold != 0 || act("pet_loot_on", 1) != "" {
		t.Fatal("disabled or enable")
	}
	var restored Entity
	w.applyPlayerData(&restored, w.snapshotPlayer(e))
	if !restored.sprites.Pets.AutoLoot {
		t.Fatal("preference not saved")
	}
	act("pet_rest", 1)
	w.tickPetLoot(now.Add(time.Second))
	if e.Gold != 0 || act("pet_loot_on", 1) == "" {
		t.Fatal("resting pet")
	}
	act("pet_follow", 1)
	w.tickPetLoot(now.Add(2 * time.Second))
	w.tickPetLoot(now.Add(3 * time.Second))
	if e.Gold != 17 || w.drops[1] != nil || w.drops[2] == nil {
		t.Fatal("pickup range or duplicate")
	}
	w.drops[2].X = 1
	if act("pet_loot_off", 1) != "" {
		t.Fatal("disable")
	}
	w.tickPetLoot(now.Add(4 * time.Second))
	if e.Gold != 17 || w.snapshotPlayer(e).Sprites.Pets.AutoLoot {
		t.Fatal("disabled pickup")
	}
}
