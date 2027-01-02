package game

import (
	"context"
	"encoding/json"
	"mirserver/internal/proto"
	"mirserver/internal/store"
	"testing"
	"time"
)

func TestFivePublicMatch(t *testing.T) {
	ctx := context.Background()
	path := t.TempDir() + "/five.db"
	db, err := store.OpenSQLite(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { db.Close() }()
	w := &World{content: loadTestContent(t)}
	now := time.Date(2027, 1, 31, 15, 59, 45, 0, time.UTC)
	player := func(name string) *Entity {
		a, err := db.Create(ctx, name, "hash", 1)
		if err != nil {
			t.Fatal(err)
		}
		return &Entity{AccountID: a.ID, Name: name, Class: 1, Level: 50, Gold: 2000}
	}
	cap, fan, other := player("Captain"), player("Fan"), player("Other")
	if err = db.ArenaSnapshot(store.PlayerData{AccountID: cap.AccountID, Name: cap.Name}, dailyDate(now)); err != nil {
		t.Fatal(err)
	}
	act := func(e *Entity, q proto.ArenaRequest) fiveState { return w.fiveAction(db, e, q, now) }
	start := proto.ArenaRequest{Action: "fiveStart", Month: "2027-01", Focus: 4}
	if s := act(cap, start); len(s.Matches) > 0 {
		t.Fatal(s)
	}
	start.Focus = 1
	s := act(cap, start)
	if len(s.Matches) != 1 || s.Used != 1 {
		t.Fatal(s)
	}
	m := s.Matches[0]
	var b fiveBattle
	if json.Unmarshal(m.Battle, &b) != nil || len(b.Frames) != 0 || m.Winner != 0 || m.Delta != 0 || b.Units[9].Name == "" {
		t.Fatal(m)
	}
	if act(cap, start).Used != 1 {
		t.Fatal("duplicate match")
	}
	bet := proto.ArenaRequest{Action: "fiveBet", Focus: 1, Fee: store.FiveStake, Target: m.ID}
	act(cap, bet)
	if cap.Gold != 2000 {
		t.Fatal("self bet")
	}
	bet.Fee = 1
	act(fan, bet)
	if fan.Gold != 2000 {
		t.Fatal("spoofed fee")
	}
	bet.Fee = store.FiveStake
	act(fan, bet)
	bet.Focus = 2
	act(fan, bet)
	act(other, bet)
	if fan.Gold != 1000 || other.Gold != 1000 {
		t.Fatal(fan.Gold, other.Gold)
	}
	db.Close()
	db, err = store.OpenSQLite(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	p, err := db.LoadPlayer(ctx, fan.AccountID)
	if err != nil || p.Gold != 1000 {
		t.Fatal(err, p.Gold)
	}
	now = now.Add(30 * time.Second)
	late := player("Late")
	act(late, bet)
	if late.Gold != 2000 {
		t.Fatal("late ticket")
	}
	s = act(cap, proto.ArenaRequest{Action: "five"})
	m = s.Matches[0]
	if m.Winner == 0 || s.Used != 0 || s.Month != "2027-02" || s.Points != 0 || json.Unmarshal(m.Battle, &b) != nil || len(b.Frames) < 2 {
		t.Fatal(s)
	}
	for i, e := range []*Entity{fan, other} {
		mail, err := db.ListMails(ctx, e.AccountID, 5)
		if err != nil {
			t.Fatal(err)
		}
		if i+1 == m.Winner {
			if len(mail) != 1 || mail[0].Attachments[0].Gold != 2000 {
				t.Fatal(mail)
			}
		} else if len(mail) > 0 {
			t.Fatal(mail)
		}
	}
}

func TestFiveSeason(t *testing.T) {
	db, err := store.OpenSQLite(context.Background(), t.TempDir()+"/five.db")
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	for i := 0; i < 30; i++ {
		day := time.Date(2027, 1, 1+i/5, 0, 0, 0, 0, time.UTC).Format(time.DateOnly)
		start := func() error { return db.StartFive(1, "hero", "2027-01", day, i, 20, 1, 50, []byte(`{"units":[]}`)) }
		if err = start(); err != nil {
			t.Fatal(err)
		}
		if err = db.SettleFive(50); err != nil {
			t.Fatal(err)
		}
		if start() == nil {
			t.Fatal("stale revision")
		}
		if i == 4 && db.StartFive(1, "hero", "2027-01", day, 5, 20, 1, 50, nil) == nil {
			t.Fatal("daily limit")
		}
		if want := map[int]string{0: "先锋骑士", 9: "破阵统帅", 29: "五军战神"}[i]; want != "" {
			titles, err := db.FiveTitles("2027-01")
			if err != nil || titles[1] != want {
				t.Fatal(err, titles)
			}
		}
	}
	b, err := db.FiveBoard(1, "2027-01", "2026-12", "2027-01-06", 60)
	if err != nil || len(b.Top) != 1 || b.Top[0].Points != 600 || b.Title != "五军战神" {
		t.Fatal(err, b)
	}
}
