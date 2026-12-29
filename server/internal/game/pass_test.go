package game

import (
	"context"
	"encoding/json"
	"mirserver/internal/store"
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestPassSeasonAndGains(t *testing.T) {
	w := sevenWorld(t)
	e := &Entity{}
	boundary := time.Date(2020, 1, 30, 16, 0, 0, 0, time.UTC)
	now := boundary.Add(-time.Second)
	for _, src := range []string{"tower", "arena", "dungeon", "event", "event"} {
		w.gainPass(e, now, src, 1)
	}
	w.gainPass(e, now, "daily", 30)
	if e.pass.Season != 1 || e.pass.XP != 100 {
		t.Fatal(e.pass)
	}
	w.gainPass(e, boundary, "event", 1)
	if e.pass.Season != 2 || e.pass.XP != 20 || w.rollPass(e, now) {
		t.Fatal(e.pass)
	}
}

func TestPassClaims(t *testing.T) {
	w := sevenWorld(t)
	now := time.Now()
	s := passSeason(now)
	e := &Entity{ID: 1, AccountID: 1, Kind: "player", Class: 1, Level: 1}
	w.recompute(e, true)
	w.gainPass(e, now, "daily", 245)
	act := func(action, track string, tier int) string {
		return w.passAction(e, passRequest{action, track, s, tier}, now)
	}
	if act("claim", "elite", 1) == "" || act("claim", "free", 3) == "" || act("unlock", "", 0) == "" || act("claim", "free", 1) != "" || act("claim", "free", 1) == "" || e.Gold != 3000 {
		t.Fatal(e.pass, e.Gold)
	}
	e.Gold = w.content.Pass.Cost
	s--
	if act("unlock", "", 0) == "" {
		t.Fatal("stale purchase")
	}
	s++
	if act("unlock", "", 0) != "" || act("unlock", "", 0) == "" || e.Gold != 0 || act("claim", "elite", 1) != "" || act("claim", "elite", 1) == "" {
		t.Fatal(e.pass, e.Gold)
	}
	w.gainPass(e, now, "daily", 10000)
	before := *e
	w.players = failingBagStore{store.NewMemory()}
	if act("all", "", 0) == "" || e.pass != before.pass || e.Gold != before.Gold || e.ach.Unlocked != 0 {
		t.Fatal("failed save leaked")
	}
	w.players = nil
	if act("all", "", 0) != "" || act("all", "", 0) == "" || e.pass.XP != 3000 || e.pass.FreeClaims != 1<<30-1 || e.pass.EliteClaims != 1<<30-1 || w.equipTitle(e, passTitle) != "" {
		t.Fatal(e.pass, e.ach)
	}
}

func TestPassOfflineSettlement(t *testing.T) {
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, filepath.Join(t.TempDir(), "pass.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	a, err := db.Create(ctx, "passuser", "fixture", 1)
	if err != nil {
		t.Fatal(err)
	}
	w := sevenWorld(t)
	w.players = db
	e := &Entity{ID: 1, AccountID: a.ID, Name: "passuser", Kind: "player", Level: 1, Class: 1, Gold: w.content.Pass.Cost}
	w.recompute(e, true)
	now := time.Now()
	w.gainPass(e, now, "daily", 300)
	for _, q := range []passRequest{{Action: "unlock", Season: passSeason(now)}, {Action: "claim", Track: "elite", Tier: 1, Season: passSeason(now)}} {
		if msg := w.passAction(e, q, now); msg != "" {
			t.Fatal(msg)
		}
	}
	data, err := db.LoadPlayer(ctx, a.ID)
	if err != nil || data.Pass != e.pass {
		t.Fatal(data.Pass, err)
	}
	next := now.Add(seasonLength)
	w.sweepPass(next)
	mails, err := db.ListMails(ctx, a.ID, 10)
	if err != nil || len(mails) != 1 {
		t.Fatal(mails, err)
	}
	att := mails[0].Attachments
	if len(att) != 2 || att[0].TplID != 206 || att[0].Count != 2 || att[1].Gold != 10000 {
		t.Fatal(att)
	}
	if !w.rollPass(e, next) || e.pass != (store.PassProgress{Season: passSeason(next)}) {
		t.Fatal(e.pass)
	}
	w.passSwept = 0
	w.sweepPass(next.Add(time.Hour))
	if mails, err = db.ListMails(ctx, a.ID, 10); err != nil || len(mails) != 1 {
		t.Fatal(mails, err)
	}
}

func TestPassWire(t *testing.T) {
	c := sevenWorld(t).content.Pass
	b, err := json.Marshal(c.state(store.PassProgress{Season: 86, XP: 845, FreeClaims: 31}, ""))
	if err != nil {
		t.Fatal(err)
	}
	if path := os.Getenv("PASS_FIXTURE"); path != "" {
		if err = os.WriteFile(path, b, 0600); err != nil {
			t.Fatal(err)
		}
	}
}
