package game

import (
	"mirserver/internal/conf"
	"mirserver/internal/game/aoi"
	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
	"testing"
	"time"
)

func TestG339Match(t *testing.T) {
	w, a, b := lfgWorld(t)
	now := time.Now()
	q := proto.LFGReq{Action: "queue", Direct: true, Activity: "组队副本"}
	w.handleLFG(a, q, now)
	b.Level = 41
	if w.handleLFG(b, q, now).Queue == "" {
		t.Fatal("outside band")
	}
	b.Level = 40
	q.Activity = "团队副本"
	if w.handleLFG(b, q, now).Queue == "" {
		t.Fatal("wrong dungeon")
	}
	q.Activity = "组队副本"
	if s := w.handleLFG(b, q, now); s.Queue != "" || !w.realm.parties.sameParty(a.AccountID, b.AccountID) {
		t.Fatal(s)
	}
	for i := int64(3); i <= 6; i++ {
		s := w.handleLFG(w.entities[i], q, now)
		if (s.Queue != "") != (i == 6) {
			t.Fatal(i, s)
		}
	}
}

func TestG339PupilJump(t *testing.T) {
	f, _ := friendFixture(t, 2)
	now := time.Now()
	w := &World{mapID: "home", terrain: loadNewbie(t), realm: &Realm{friends: f, defs: map[string]conf.MapDef{"home": {}}}}
	v := f.users[2]
	v.session = &net.Session{}
	v.world = w
	v.x, v.y = w.terrain.Spawn()
	b := &mentorBook{pupils: map[int64][]int64{1: {2}}, records: map[int64]store.MentorRecord{2: {Teacher: 1}}, online: map[int64]mentorLive{2: {name: "p", session: v.session, world: w}}}
	e := &Entity{AccountID: 1, Level: 100}
	jump := func(name string) bool {
		to, x, y, _ := b.pupilJump(w, e, name, now)
		return to == w && x == v.x && y == v.y
	}
	if jump("stranger") {
		t.Fatal("arbitrary name")
	}
	w.instance = true
	if jump("p") {
		t.Fatal("instance")
	}
	w.instance = false
	v.dead = true
	if jump("p") {
		t.Fatal("dead")
	}
	v.dead = false
	if !jump("p") || jump("p") {
		t.Fatal("destination or cooldown")
	}
	now = now.Add(time.Minute)
	delete(b.records, 2)
	if jump("p") {
		t.Fatal("former student")
	}
}

func TestG339Loot(t *testing.T) {
	w, a, b := lfgWorld(t)
	now := time.Now()
	w.grid = aoi.New()
	w.content.Items = map[int]ItemTpl{201: {TplID: 201, Name: "gem"}}
	w.drops = map[int64]*Drop{}
	p := w.realm.parties
	p.invite(a, b, now)
	p.accept(b, a, w.mapID, now)
	if p.setLoot(b.AccountID, "round") == "" || p.setLoot(a.AccountID, "round") != "" {
		t.Fatal("leader only")
	}
	drop := func(id int64) *Drop {
		d := &Drop{ID: id, TplID: 201, Count: 1, Level: 2, Luck: true, Expire: now.Add(time.Minute)}
		w.drops[id] = d
		if !w.sharePickup(b, d, now) {
			t.Fatal("not shared")
		}
		return d
	}
	drop(1)
	drop(2)
	if len(w.drops) != 0 || !a.Inv[0].Luck || b.Inv[0].Level != 2 || !a.dirty || !b.dirty {
		t.Fatal("rotation or gear metadata")
	}
	p.setLoot(a.AccountID, "roll")
	d := drop(3)
	vote := func(e *Entity, v string) string { return w.voteLoot(e, d, v, now) }
	if vote(w.entities[3], "need") == "" || vote(a, "greed") != "" || vote(a, "need") == "" || vote(b, "need") != "" || vote(b, "need") == "" || bagCount(b, 201) != 2 || w.drops[3] != nil {
		t.Fatal("priority/duplicate/ineligible")
	}
	d = drop(4)
	vote(a, "pass")
	w.tickDrops(now.Add(16 * time.Second))
	if !d.passed || d.roll != nil || w.drops[4] == nil || w.sharePickup(a, d, now) {
		t.Fatal("timeout must release drop")
	}
	d = drop(5)
	vote(a, "need")
	a.X = 100
	vote(b, "greed")
	if bagCount(b, 201) != 3 {
		t.Fatal("moved winner")
	}
	a.X = 0
	d = drop(6)
	vote(a, "need")
	p.leave(a.AccountID)
	w.tickDrops(now.Add(16 * time.Second))
	if w.drops[6] == nil {
		t.Fatal("disbanded winner")
	}
}
