package game

import (
	"context"
	"fmt"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/store"
)

func friendFixture(t *testing.T, n int) (*friendBook, func() *friendBook) {
	t.Helper()
	path := filepath.Join(t.TempDir(), "friends.db")
	var c Content
	if err := c.loadFriends("../../configs/friends.yaml"); err != nil || c.Friends.Seconds == 0 {
		t.Fatal(err)
	}
	var db *store.SQLiteStore
	reopen := func() *friendBook {
		if db != nil {
			db.Close()
		}
		var err error
		db, err = store.OpenSQLite(context.Background(), path)
		if err != nil {
			t.Fatal(err)
		}
		b, err := newFriendBook(db, c.Friends)
		if err != nil {
			t.Fatal(err)
		}
		return b
	}
	b := reopen()
	t.Cleanup(func() { db.Close() })
	for i := 1; i <= n; i++ {
		a, err := db.Create(context.Background(), fmt.Sprintf("user%d", i), "test", 1)
		if err != nil {
			t.Fatal(err)
		}
		b.user(a.ID, a.Username, 0)
	}
	return b, reopen
}
func TestFriendOfflineRequestAndBlock(t *testing.T) {
	b, reopen := friendFixture(t, 3)
	now := time.Now()
	act := func(id int64, a, name string) {
		t.Helper()
		msg, _ := b.action(id, a, name, "", now)
		if msg == "操作失败，请重试" {
			t.Fatal(msg)
		}
	}
	act(1, "request", "user2")
	b = reopen()
	if r := b.rows(2); len(r) != 1 || r[0].Kind != "request" {
		t.Fatal(r)
	}
	act(1, "accept", "user2")
	if b.users[1].count() != 0 {
		t.Fatal("self accept")
	}
	act(2, "decline", "user1")
	if len(b.rows(2)) != 0 {
		t.Fatal("decline")
	}
	act(1, "request", "user2")
	act(2, "accept", "user1")
	if b.users[1].count() != 1 || b.users[2].count() != 1 {
		t.Fatal("mutual")
	}
	act(1, "remove", "user2")
	if len(b.rows(2))+len(b.rows(1)) != 0 {
		t.Fatal("remove")
	}
	act(1, "request", "user2")
	act(2, "block", "user1")
	act(1, "block", "user2")
	act(2, "unblock", "user1")
	b = reopen()
	act(2, "request", "user1")
	if !b.exclusions(2)[1] || !b.exclusions(1)[2] || !b.blocked(2, 1) || b.rows(1)[0].Kind != "block" || len(b.rows(1)) != 1 {
		t.Fatal("block")
	}
	if msg, _ := b.action(2, "send", "user1", "hello", now); msg == "" {
		t.Fatal("blocked chat")
	}
	w := &World{realm: &Realm{friends: b}}
	if w.tradeCheck(&Entity{ID: 1, AccountID: 1}, &Entity{ID: 2, AccountID: 2, Kind: "player"}) != msgInvalidTarget {
		t.Fatal("blocked invite")
	}
	act(1, "unblock", "user2")
	if b.blocked(1, 2) {
		t.Fatal("unblock")
	}
}
func TestFriendCap(t *testing.T) {
	b, _ := friendFixture(t, 53)
	now := time.Now()
	b.action(1, "request", "user52", "", now)
	for i := 2; i <= 51; i++ {
		b.action(1, "request", fmt.Sprintf("user%d", i), "", now)
		b.action(int64(i), "accept", "user1", "", now)
	}
	b.action(52, "accept", "user1", "", now)
	b.action(53, "request", "user1", "", now)
	if b.users[1].count() != 50 || b.users[52].count() != 0 || len(b.rows(1)) != 50 {
		t.Fatal("cap at request and accept")
	}
}
func TestFriendWhisperPersistence(t *testing.T) {
	b, reopen := friendFixture(t, 2)
	now := time.Now()
	b.action(1, "request", "user2", "", now)
	b.action(2, "accept", "user1", "", now)
	send := func(s string) string { msg, _ := b.action(1, "send", "user2", s, now); return msg }
	if send(strings.Repeat("你", b.cfg.Runes+1)) == "" || send("hello") != "" || send("spam") == "" {
		t.Fatal("length/rate")
	}
	for i := 1; i <= 51; i++ {
		now = now.Add(time.Minute)
		if msg := send(fmt.Sprint(i)); msg != "" {
			t.Fatal(msg)
		}
	}
	b = reopen()
	if b.rows(2)[0].Unread != 50 {
		t.Fatal("unread")
	}
	_, h := b.action(2, "history", "user1", "", now)
	if len(h) != 50 || h[0].Text != "2" || h[49].Text != "51" || h[0].Mine {
		t.Fatal(h)
	}
	b = reopen()
	if b.rows(2)[0].Unread != 0 {
		t.Fatal("read persisted")
	}
}
func TestFriendPresenceAndOrder(t *testing.T) {
	b, _ := friendFixture(t, 3)
	now := time.Now()
	for _, id := range []int64{2, 3} {
		b.action(1, "request", fmt.Sprintf("user%d", id), "", now)
		b.action(id, "accept", "user1", "", now)
	}
	e := &Entity{AccountID: 3, Name: "user3", sess: &net.Session{}}
	b.presence(e, "lorencia")
	b.presence(e, "devias")
	if r := b.rows(1)[0]; !r.Online || r.Name != "user3" || r.Zone != "devias" {
		t.Fatal(r)
	}
	b.presence(e, "")
	if r := b.rows(1)[1]; r.Online || r.Last < now.Unix() || r.Zone != "" {
		t.Fatal(r)
	}
}

func TestFriendIntimacy(t *testing.T) {
	b, reopen := friendFixture(t, 2)
	now := time.Now()
	b.action(1, "request", "user2", "", now)
	b.action(2, "accept", "user1", "", now)
	for _, u := range b.users {
		u.session = &net.Session{}
	}
	parties := newPartyBook()
	d := time.Duration(b.cfg.Seconds) * time.Second
	b.tick(parties, now)
	parties.byAccount[1] = &party{}
	parties.byAccount[2] = parties.byAccount[1]
	b.tick(parties, now.Add(d))
	if b.rows(1)[0].Points != 0 {
		t.Fatal("premature reward")
	}
	b.tick(parties, now.Add(2*d))
	b.tick(parties, now.Add(2*d))
	b = reopen()
	for _, id := range []int64{1, 2} {
		if b.rows(id)[0].Points != b.cfg.Points {
			t.Fatal("mutual points")
		}
	}
}
