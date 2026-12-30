package game

import (
	"context"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestGuildAuction(t *testing.T) {
	ctx := context.Background()
	dir := filepath.Join(moduleRoot(t), "configs")
	content, err := LoadContent(dir)
	if err != nil {
		t.Fatal(err)
	}
	cfg := defaultGuildConfig()
	if err = cfg.LoadRaid(filepath.Join(dir, "guildraid.yaml"), content.Items); err != nil {
		t.Fatal(err)
	}
	r := cfg.Raid
	if err = r.LoadAuction(filepath.Join(dir, "guildauction.yaml"), content.Items); err != nil {
		t.Fatal(err)
	}
	r.HP = 30
	realm, db := newGuildTestRealm(t, cfg)
	a, err := db.Create(ctx, "chief", "h", 1)
	if err != nil {
		t.Fatal(err)
	}
	b, err := db.Create(ctx, "mate", "h", 1)
	if err != nil {
		t.Fatal(err)
	}
	g, err := db.CreateGuild(ctx, store.GuildCreate{Name: "星辰", LeaderAccountID: a.ID})
	if err != nil {
		t.Fatal(err)
	}
	if _, err = db.AddMember(ctx, store.GuildAddMember{GuildID: g.ID, AccountID: b.ID, MaxMembers: 10}); err != nil {
		t.Fatal(err)
	}
	now := time.Now()
	day := dailyDate(now)
	var dealt int
	strike := r.strike(&Entity{AccountID: a.ID}, proto.GuildRaidReq{Day: day, Hit: 1}, now, &dealt)
	if _, err = db.ChangeSupply(ctx, g.ID, a.ID, day, strike); err != nil {
		t.Fatal(err)
	}
	if _, err = db.ChangeSupply(ctx, g.ID, a.ID, day, strike); err == nil {
		t.Fatal("duplicate kill")
	}
	view, err := realm.guilds.syncOf(g.ID)
	if err != nil || len(view.Lots) != 1 || view.Lots[0].Next != 100 {
		t.Fatalf("lots %+v %v", view.Lots, err)
	}
	lot := view.Lots[0].Lot
	bid := func(id int64, price int, want error) {
		t.Helper()
		got := db.BidGuildLot(ctx, id, proto.GuildBid{GuildID: g.ID, Lot: lot, Price: price})
		if got != want {
			t.Fatalf("bid %d: %v want %v", price, got, want)
		}
	}
	bid(b.ID+1, 100, store.ErrGuildMemberNotFound)
	bid(a.ID, 100, store.ErrGuildBalance)
	for _, id := range []int64{a.ID, b.ID} {
		if _, _, _, err = db.Donate(ctx, id, g.ID, day, 3, 130); err != nil {
			t.Fatal(err)
		}
	}
	bid(a.ID, 100, nil)
	bid(a.ID, 120, store.ErrGuildBid)
	bid(b.ID, 100, store.ErrGuildBid)
	bid(b.ID, 121, store.ErrGuildBid)
	bid(b.ID, 120, nil)
	if err = db.RemoveMember(ctx, b.ID, g.ID); err == nil {
		t.Fatal("leader escaped hold")
	}
	_, q, err := db.GuildSupply(ctx, g.ID, day)
	if err != nil || q[a.ID].Spent != 0 || q[b.ID].Spent != 120 {
		t.Fatalf("refund %+v %v", q, err)
	}
	end := now.Unix() + r.Auction.Seconds
	if id, _, err := db.SettleGuildLot(ctx, end-1); err != nil || id != 0 {
		t.Fatal("early settlement", err)
	}
	if id, m, err := db.SettleGuildLot(ctx, end); err != nil || id != g.ID || m.AccountID != b.ID {
		t.Fatalf("settlement %+v %v", m, err)
	}
	if id, _, err := db.SettleGuildLot(ctx, end); err != nil || id != 0 {
		t.Fatal("double settlement", err)
	}
	bid(a.ID, 140, store.ErrGuildBid)
	mails, err := db.ListMails(ctx, b.ID, 10)
	if err != nil || len(mails) != 1 || len(mails[0].Attachments) != 1 || mails[0].Attachments[0].TplID != 204 || mails[0].Attachments[0].Count != 3 {
		t.Fatalf("delivery %+v %v", mails, err)
	}
	if err = db.RemoveMember(ctx, b.ID, g.ID); err != nil {
		t.Fatal(err)
	}
}
