package game

import (
	"strings"
	"testing"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/store"
)

func TestHornConsumeCooldownMute(t *testing.T) {
	c, err := LoadAnnouncements("../../configs/announce.yaml")
	if err != nil {
		t.Fatal(err)
	}
	w := &World{realm: &Realm{announcements: c}, content: &Content{Items: map[int]ItemTpl{hornID: {TplID: hornID, Type: "horn", Stack: 99}}}}
	e := &Entity{AccountID: 5, ID: 12, Kind: "player"}
	e.Inv[0] = Item{TplID: hornID, Count: 2}
	sess := &net.Session{}
	w.bySession = map[string]int64{sess.ID(): 12}
	w.entities = map[int64]*Entity{12: e}
	w.realm.announcements.MutedCharacters = []int64{5}
	w.handleChat(sess, "horn", "禁言测试")
	if e.Inv[0].Count != 2 || e.lastChat.IsZero() {
		t.Fatal("mute bypass or test missed sender")
	}
	w.realm.announcements.MutedCharacters = nil
	now := time.Now()
	if ok, _, _ := w.tryUseItem(e, hornID); ok {
		t.Fatal("generic use burned a horn")
	}
	for _, text := range []string{" ", "a\nb", strings.Repeat("喊", 61)} {
		if w.useHorn(e, text, now) == "" {
			t.Fatal("invalid horn accepted")
		}
	}
	w.players = failingBagStore{store.NewMemory()}
	if w.useHorn(e, "集合", now) == "" || e.Inv[0].Count != 2 || e.HornReadyMS != 0 {
		t.Fatal("failed save consumed horn")
	}
	w.players = store.NewMemory()
	if reason := w.useHorn(e, "集合", now); reason != "" || e.Inv[0].Count != 1 {
		t.Fatal(reason)
	}
	saved, err := w.players.LoadPlayer(t.Context(), 5)
	if err != nil || saved.HornReadyMS != now.Add(time.Minute).UnixMilli() || saved.Inventory[0].Count != 1 {
		t.Fatal("deadline not persisted", err)
	}
	if w.useHorn(e, "集合", now.Add(59*time.Second)) == "" || e.Inv[0].Count != 1 {
		t.Fatal("cooldown bypass")
	}
	if w.useHorn(e, "集合", now.Add(time.Minute)) != "" || !slotEmpty(e.Inv[0]) || w.useHorn(e, "集合", now.Add(2*time.Minute)) == "" {
		t.Fatal("expiry or empty bag")
	}
}

func TestAnnouncementSchedule(t *testing.T) {
	c := AnnounceConfig{Schedule: []scheduledNotice{{EverySec: 30, Text: "维护"}}}
	now := time.Now()
	calls := 0
	for _, sec := range []int{0, 29, 30, 30, 120, 121} {
		c.tick(now.Add(time.Duration(sec)*time.Second), func(text, kind string) {
			if text != "维护" || kind != "announcement" {
				t.Fatal(text, kind)
			}
			calls++
		})
	}
	if calls != 2 {
		t.Fatal(calls)
	}
}
