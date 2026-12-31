package store

import (
	"context"
	"path/filepath"
	"testing"
	"time"
)

func TestPacketSplit(t *testing.T) {
	for _, total := range []int{10, 11, 57, 1000000} {
		var sums [10]int
		for range 20000 {
			left := total
			for i := range sums {
				n := 10 - i
				g := drawGold(left, n)
				if g < 1 || g > left-n+1 || g > 2*left/n {
					t.Fatal(left, n, g)
				}
				sums[i] += g
				left -= g
			}
			if left != 0 {
				t.Fatal(left)
			}
		}
		for _, s := range sums {
			if s < total*1900 || s > total*2100 {
				t.Fatal(sums)
			}
		}
	}
}
func TestPacketEscrow(t *testing.T) {
	ctx := context.Background()
	s, err := OpenSQLite(ctx, filepath.Join(t.TempDir(), "packet.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer s.Close()
	user := func(name string) PlayerData {
		a, err := s.Create(ctx, name, "hash", 1)
		if err != nil {
			t.Fatal(err)
		}
		return PlayerData{AccountID: a.ID, Name: name, Level: 10, Gold: 1000}
	}
	a, b := user("Alice"), user("Bob")
	now := time.Date(2026, 1, 1, 12, 0, 0, 0, time.UTC)
	r := PacketRules{10, 1000, 10, 2, 1, 1}
	run := func(u *PlayerData, q PacketRequest, want string) Packet {
		t.Helper()
		p, g, e := s.RedPacket(r, q, *u, now, "")
		if e != nil {
			if e.Error() != want {
				t.Fatalf("%v: %v want %s", q, e, want)
			}
		} else {
			if want != "" {
				t.Fatal("accepted", q)
			}
			u.Gold = g
		}
		return p
	}
	send := PacketRequest{Action: "send", Channel: "world", Total: 100, Count: 2}
	a.Level--
	run(&a, send, "等级不足")
	a.Level++
	p := run(&a, send, "")
	claim := PacketRequest{Action: "claim", ID: p.ID}
	got := run(&b, claim, "")
	run(&b, claim, "已经领取")
	send.Count = 1
	p2 := run(&a, send, "")
	run(&a, send, "今日发送已达上限")
	claim.ID = p2.ID
	run(&b, claim, "今日领取已达上限")
	if run(&a, claim, "").King != 1 {
		t.Fatal("king")
	}
	now = now.Add(time.Minute)
	claim.ID = p.ID
	run(&a, claim, "已抢完或已过期")
	for _, n := range []int{1, 0} {
		m, e := s.ExpirePackets(now)
		if e != nil || len(m) != n {
			t.Fatal(m, e)
		}
	}
	mails, e := s.ListMails(ctx, a.AccountID, 10)
	if e != nil || len(mails) != 1 || mails[0].Attachments[0].Gold+got.Claims[0].Gold != 100 || b.Gold != 1000+got.Claims[0].Gold || a.Gold != 900 {
		t.Fatal(mails, e)
	}
	now = now.Add(24 * time.Hour)
	send.Channel = "guild"
	run(&a, send, "请先加入战盟")
	if _, err = s.db.Exec(`INSERT INTO guilds(id,name,leader_account_id) VALUES(1,'g',?);`, a.AccountID); err != nil {
		t.Fatal(err)
	}
	if _, err = s.db.Exec(`INSERT INTO guild_members(account_id,guild_id) VALUES(?,1)`, a.AccountID); err != nil {
		t.Fatal(err)
	}
	claim.ID = run(&a, send, "").ID
	run(&b, claim, "红包不存在或不属于本盟")
}
