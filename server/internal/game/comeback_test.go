package game

import (
	"context"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestComebackLoginCooldownAndClaims(t *testing.T) {
	w := sevenWorld(t)
	db, err := store.OpenSQLite(context.Background(), filepath.Join(t.TempDir(), "journey.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	a, err := db.Create(context.Background(), "returner", "fixture", 1)
	if err != nil {
		t.Fatal(err)
	}
	w.players = db
	e := &Entity{AccountID: a.ID, Kind: "player", Level: 30, Class: 1}
	now := time.Now().Truncate(time.Second)
	if w.comebackEligible(e, now) {
		t.Fatal("first login")
	}
	e.lastSeen = now.Add(-72*time.Hour + time.Second).Unix()
	if w.comebackEligible(e, now) {
		t.Fatal("early trigger")
	}
	e.lastSeen--
	if err = w.bankOffline(e, now); err != nil || e.ach.ComebackStart != now.Unix() {
		t.Fatal("qualifying login", err, e.ach)
	}
	req := journeyRequest{"daily", 1, now.Unix()}
	w.claimJourney(e, journeyRequest{"daily", 2, now.Unix()}, now)
	w.claimJourney(e, journeyRequest{"daily", 1, now.Unix() - 1}, now)
	if e.Gold != 0 {
		t.Fatal("future or stale request")
	}
	w.players = failingBagStore{store.NewMemory()}
	w.claimJourney(e, req, now)
	if e.Gold != 0 || e.ach.ComebackClaims != 0 {
		t.Fatal("failed save leaked")
	}
	w.players = db
	total := 0
	for i, gold := range w.content.Comeback.Daily {
		req.ID = i + 1
		at := now.Add(time.Duration(i) * 24 * time.Hour)
		w.claimJourney(e, req, at)
		total += gold
		restored := &Entity{AccountID: a.ID, Kind: "player"}
		if ok, err := w.loadPlayerInto(restored); !ok || err != nil {
			t.Fatal(err)
		}
		e = restored
		w.claimJourney(e, req, at)
		if e.Gold != total || w.comebackDay(e, at) != i+1 {
			t.Fatal(i, e.Gold, total)
		}
	}
	if w.comebackDay(e, now.Add(7*24*time.Hour)) != 0 {
		t.Fatal("expired")
	}
	if err := w.bankOffline(e, now.Add(27*24*time.Hour)); err != nil || e.ach.ComebackClaims != 127 {
		t.Fatal("reset before cooldown", err)
	}
	if err := w.bankOffline(e, now.Add(30*24*time.Hour)); err != nil || e.ach.ComebackClaims != 0 || e.ach.ComebackStart == req.Start {
		t.Fatal("no refresh", err)
	}
}

func TestComebackExperience(t *testing.T) {
	w := sevenWorld(t)
	e := &Entity{Kind: "player", Level: 30}
	e.ach.ComebackStart = time.Now().Unix()
	w.grantExp(e, 100)
	if e.Exp != 150 {
		t.Fatal(e.Exp)
	}
	e.ach.ComebackStart -= 7 * daySeconds
	w.grantExp(e, 100)
	if e.Exp != 250 {
		t.Fatal(e.Exp)
	}
}

func TestJourneyGuideSteps(t *testing.T) {
	w := sevenWorld(t)
	w.players = store.NewMemory()
	e := &Entity{AccountID: 1, Kind: "player", Level: 1, Class: 1, SkillLevel: map[int]int{1: 1}}
	now := time.Now()
	if w.journey(e, now).Done != 0 {
		t.Fatal("innate skill")
	}
	e.ach.Kills = 1
	e.Str = 25
	e.Inv[0] = Item{TplID: 1, Count: 1}
	if ok, msg, _ := w.tryEquip(e, 0); !ok {
		t.Fatal(msg)
	}
	e.SkillLevel[101] = 1
	e.markGuide(guideGuild)
	e.markGuide(guideMarket)
	e.tower.Best = 1
	if w.journey(e, now).Done != 63 {
		t.Fatal(e.ach)
	}
	e.Equip = nil
	total := 0
	for i, g := range w.content.Comeback.Guide {
		req := journeyRequest{Action: "guide", ID: i + 1}
		if i > 0 {
			w.claimJourney(e, req, now)
			if e.Gold != total {
				t.Fatal("early step", i)
			}
		}
		e.Level = g.Level
		w.claimJourney(e, req, now)
		total += g.Gold
		e = &Entity{AccountID: 1, Kind: "player"}
		if ok, err := w.loadPlayerInto(e); !ok || err != nil {
			t.Fatal(err)
		}
		w.claimJourney(e, req, now)
		if e.Gold != total || e.ach.GuideDone != 63 {
			t.Fatal("restore or replay", i, e.Gold, e.ach)
		}
	}
}
