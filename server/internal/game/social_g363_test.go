package game

import (
	"context"
	"testing"
	"time"

	"mirserver/internal/conf"
	"mirserver/internal/game/aoi"
	"mirserver/internal/net"
	"mirserver/internal/store"
)

func TestG363Graduation(t *testing.T) {
	_, b := mentorFixture(t)
	pair(t, b, 2, time.Now())
	b.graduateGift(2, "soul", 1)
	v := b.online[2]
	v.level = 100
	b.online[2] = v
	b.progress(b.records[1], b.records[2], false)
	for id, choice := range map[int64]string{1: "chaos", 2: "soul"} {
		b.graduateGift(id, "bad", 1)
		b.graduateGift(id, choice, 2)
		if graduationCredits(b.records[id]) != 1 {
			t.Fatal("invalid claim")
		}
		b.graduateGift(id, choice, 1)
		b.graduateGift(id, choice, 1)
		fresh, err := newMentorBook(b.db, b.cfg)
		if err != nil || graduationCredits(fresh.records[id]) != 0 {
			t.Fatal("receipt", err)
		}
		mails, err := b.db.ListMails(context.Background(), id, 10)
		want := map[string]store.MailAttachment{"chaos": {TplID: tplChaos, Count: 2}, "soul": {TplID: tplSoul, Count: 3}}[choice]
		if err != nil || len(mails) != 4 || len(mails[0].Attachments) != 1 || mails[0].Attachments[0].TplID != want.TplID || mails[0].Attachments[0].Count != want.Count {
			t.Fatal(mails, err)
		}
	}
}
func TestG363Summon(t *testing.T) {
	b, _ := friendFixture(t, 2)
	now := time.Now()
	w := &World{mapID: "home", terrain: loadNewbie(t), realm: &Realm{friends: b, defs: map[string]conf.MapDef{"home": {}}}}
	a, c := b.users[1], b.users[2]
	a.world = w
	c.world = w
	a.session = &net.Session{}
	c.session = &net.Session{}
	x, y := w.terrain.Spawn()
	e := &Entity{AccountID: 1, sess: a.session, X: x, Y: y}
	r := &Entity{AccountID: 2, sess: c.session}
	send := func() { b.friendSummon(w, e, "summon", c.name, "", now) }
	send()
	if c.summon.from != 0 {
		t.Fatal("stranger")
	}
	p := store.FriendPair{Sender: mutual}
	a.pairs[2] = p
	c.pairs[1] = p
	send()
	token := summonToken(c.summon)
	travel := func(tok string, at time.Time) bool {
		to, tx, ty, _ := b.friendSummon(w, r, "travel", a.name, tok, at)
		return to == w && tx == x && ty == y
	}
	if travel("", now) || travel(token, now.Add(partyInviteTTL)) {
		t.Fatal("invalid offer")
	}
	w.instance = true
	if travel(token, now) {
		t.Fatal("instance")
	}
	w.instance = false
	if !travel(token, now) || travel(token, now) {
		t.Fatal("single use")
	}
	send()
	if c.summon.from != 0 {
		t.Fatal("cooldown")
	}
	now = now.Add(time.Minute)
	send()
	token = summonToken(c.summon)
	p.Blocks = 1
	c.pairs[1] = p
	if travel(token, now) {
		t.Fatal("blocked after invite")
	}
	p.Blocks = 0
	c.pairs[1] = p
	b.friendSummon(w, r, "refuse", a.name, token, now)
	if travel(token, now) || c.summon.from != 0 {
		t.Fatal("declined")
	}

}
func TestG363Loot(t *testing.T) {
	w, a, b := lfgWorld(t)
	now := time.Now()
	w.grid = aoi.New()
	w.drops = map[int64]*Drop{}
	w.content.Items = map[int]ItemTpl{3: {TplID: 3, Name: "sword"}}
	p := w.realm.parties
	p.invite(a, b, now)
	p.accept(b, a, w.mapID, now)
	drop := func(id int64, level int) *Drop {
		d := &Drop{ID: id, TplID: 3, Level: level, Count: 1}
		w.drops[id] = d
		if !w.sharePickup(a, d, now) {
			t.Fatal("not allocated")
		}
		return d
	}
	p.setLoot(a.AccountID, "hybrid")
	drop(1, 0)
	drop(2, 1)
	d := drop(3, 7)
	if bagCount(a, 3) != 1 || bagCount(b, 3) != 1 || d.roll == nil {
		t.Fatal("hybrid")
	}
	p.setLoot(a.AccountID, "random")
	b.Dead = true
	drop(4, 7)
	if bagCount(a, 3) != 2 || d.roll == nil {
		t.Fatal("random eligibility or existing ballot")
	}
}
