package store

import (
	"context"
	"testing"
	"time"

	"mirserver/internal/proto"
)

func TestGuildLotExpiryAndMailRetry(t *testing.T) {
	ctx := context.Background()
	db := openGuildDB(t)
	a, err := db.Create(ctx, "buyer", "h", 1)
	if err != nil {
		t.Fatal(err)
	}
	g, err := db.CreateGuild(ctx, GuildCreate{Name: "Sun", LeaderAccountID: a.ID})
	if err != nil {
		t.Fatal(err)
	}
	const day = "2026-12-31"
	if _, _, _, err = db.Donate(ctx, a.ID, g.ID, day, 1, 100); err != nil {
		t.Fatal(err)
	}
	now := time.Now().Unix()
	for _, end := range []int64{now - 1, now + 600} {
		_, err = db.ChangeSupply(ctx, g.ID, a.ID, day, func(_, _ int, _ bool, s *GuildSupply, _ *GuildQuota) (*MailDraft, error) {
			s.NewLot = &RaidLot{Tpl: 204, Count: 1, Start: 30, Step: 10, Deadline: end}
			return nil, nil
		})
		if err != nil {
			t.Fatal(err)
		}
	}
	lots, err := db.GuildLots(ctx, g.ID)
	if err != nil || len(lots) != 2 {
		t.Fatal(lots, err)
	}
	bid := proto.GuildBid{GuildID: g.ID, Lot: lots[0].Lot, Price: 30}
	if err = db.BidGuildLot(ctx, a.ID, bid); err != ErrGuildBid {
		t.Fatal("expired bid", err)
	}
	if gid, m, err := db.SettleGuildLot(ctx, now); err != nil || gid != g.ID || m.ID != 0 {
		t.Fatal("unsold", m, err)
	}
	bid.Lot = lots[1].Lot
	if err = db.BidGuildLot(ctx, a.ID, bid); err != nil {
		t.Fatal(err)
	}
	if err = db.DisbandGuild(ctx, g.ID, a.ID); err == nil {
		t.Fatal("disband bypassed hold")
	}
	if _, err = db.db.Exec(`CREATE TRIGGER reject_mail BEFORE INSERT ON mails BEGIN SELECT RAISE(ABORT,'mail unavailable'); END`); err != nil {
		t.Fatal(err)
	}
	if _, _, err = db.SettleGuildLot(ctx, now+600); err == nil {
		t.Fatal("expected failure")
	}
	if _, err = db.db.Exec(`DROP TRIGGER reject_mail`); err != nil {
		t.Fatal(err)
	}
	if gid, m, err := db.SettleGuildLot(ctx, now+600); err != nil || gid != g.ID || m.ID == 0 {
		t.Fatal("retry", m, err)
	}
	_, q, err := db.GuildSupply(ctx, g.ID, day)
	if err != nil || q[a.ID].Spent != 30 {
		t.Fatal("double charge", q, err)
	}
}
