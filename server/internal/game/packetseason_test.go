package game

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestPacketSeason(t *testing.T) {
	b, reopen := friendFixture(t, 6)
	c := loadTestContent(t)
	w := &World{players: b.db, content: c}
	rules, err := LoadPacketRules("../../configs/redpacket.yaml")
	if err != nil {
		t.Fatal(err)
	}
	next := time.Date(2026, 12, 31, 16, 0, 0, 0, time.UTC)
	now := next.Add(-time.Second)
	board := func(id int64) map[string]any { return w.countSeasonBoard(store.PacketSeason, c.PacketSeason, id, now) }
	send := func(id int64, total int) int64 {
		t.Helper()
		u := store.PlayerData{AccountID: id, Name: fmt.Sprintf("user%d", id), Level: 10, Gold: 100000}
		month := ""
		if len(c.PacketSeason) > 0 {
			month = raceMonth(now)
		}
		p, gold, err := b.db.RedPacket(rules, store.PacketRequest{Action: "send", Channel: "world", Total: total, Count: 1}, u, now, month)
		if total > u.Gold {
			if err == nil {
				t.Fatal("overspend")
			}
			return 0
		}
		if err != nil || gold != u.Gold-total {
			t.Fatal(p, gold, err)
		}
		return p.ID
	}
	send(3, 400)
	packet := send(3, 500)
	send(2, 800)
	send(1, 800)
	send(4, 100001)
	if _, _, err := b.db.RedPacket(rules, store.PacketRequest{Action: "claim", ID: packet}, store.PlayerData{AccountID: 4, Name: "user4", Level: 10}, now, raceMonth(now)); err != nil {
		t.Fatal(err)
	}
	b = reopen()
	w.players = b.db
	top := board(4)["top"].([]craftPlace)
	if len(top) != 3 || top[0].Name != "user3" || top[0].Count != 900 || top[1].Name != "user1" || top[2].Name != "user2" || top[2].Count != 800 || board(4)["me"].(craftPlace).Rank != 0 {
		t.Fatal(top)
	}
	now = next
	send(3, 123)
	awards := c.PacketSeason
	c.PacketSeason = nil
	send(3, 456)
	if board(3) != nil {
		t.Fatal("disabled board")
	}
	c.PacketSeason = awards
	r := &Realm{players: b.db, content: c, log: discardLog()}
	r.settlePacketSeason(now)
	r.settlePacketSeason(now)
	for i, want := range []int{60000, 30000, 100000, 0} {
		mails, err := b.db.ListMails(context.Background(), int64(i+1), 10)
		if err != nil || want == 0 && len(mails) != 0 || want > 0 && (len(mails) != 1 || mails[0].Attachments[0].Gold != want) {
			t.Fatal(i, mails, err)
		}
	}
	if board(3)["me"].(craftPlace).Count != 123 {
		t.Fatal(board(3))
	}
}

func TestPacketSeasonConfig(t *testing.T) {
	var c Content
	path := filepath.Join(t.TempDir(), "packetseason.yaml")
	if err := c.loadPacketSeason(path); err != nil || len(c.PacketSeason) != 0 {
		t.Fatal(err)
	}
	for _, gold := range []string{"[2,1]", "[3,2,0]", "[1,2,3]", "[1000001,2,1]"} {
		if err := os.WriteFile(path, []byte("gold: "+gold), 0600); err != nil {
			t.Fatal(err)
		}
		if c.loadPacketSeason(path) == nil {
			t.Fatal(gold)
		}
	}
}
