package game

import (
	"context"
	"fmt"
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestFinderRoleEnforcement(t *testing.T) {
	w, a, b := lfgWorld(t)
	now := time.Now()
	a.Class, b.Class = 1, 2
	post := proto.LFGReq{Action: "post", Activity: "组队副本", MinLevel: 1, Need: "mage"}
	if w.handleLFG(a, post, now).OK {
		t.Fatal("unknown role")
	}
	post.Need = "healer"
	s := w.handleLFG(a, post, now)
	if s.Role != "tank" || len(s.Rows) != 1 || s.Rows[0].Need != "healer" {
		t.Fatal(s)
	}
	join := proto.LFGReq{Action: "join", ID: s.Rows[0].ID, Direct: true, Need: "healer"}
	if w.handleLFG(b, join, now).OK {
		t.Fatal("spoofed role")
	}
	q := proto.LFGReq{Action: "queue", Activity: post.Activity, Direct: true}
	if w.handleLFG(b, q, now).Queue == "" {
		t.Fatal("matched dps")
	}
	c := w.entities[3]
	c.Class = 3
	join.Direct = false
	if !w.handleLFG(c, join, now).OK {
		t.Fatal("healer not invited")
	}
	c.Class = 2
	if w.partyReply(c, a.ID, true, now) == msgOK {
		t.Fatal("stale invitation accepted")
	}
	c.Class = 6
	if !w.handleLFG(c, q, now).OK || !w.realm.parties.sameParty(a.AccountID, c.AccountID) {
		t.Fatal("healer not matched")
	}
}

func TestSoloChallenge(t *testing.T) {
	for _, outcome := range []string{"clear", "timeout", "wipe"} {
		t.Run(outcome, func(t *testing.T) {
			r, db := depthRealm(t)
			start := time.Date(2026, 1, 11, 23, 59, 59, 0, shanghai)
			var arena *World
			callWorld(t, r.World("lorencia"), func(w *World) error {
				e := &Entity{AccountID: 1}
				initPlayer(e)
				e.Kind = "player"
				e.Level = 30
				e.Gold = 10000
				e.dungeonUsage = store.TowerProgress{Day: dailyDate(start), Used: 2, Keystone: 4}
				q := proto.DungeonRequest{Action: "solo"}
				if team, _ := w.dungeonLobby(e, q, start); len(team) > 0 {
					return fmt.Errorf("stale fee accepted")
				}
				q.Fee = 5000
				q.Depth = 1
				if team, _ := w.dungeonLobby(e, q, start); len(team) > 0 {
					return fmt.Errorf("solo keystone")
				}
				q.Depth = 0
				team, msg := w.dungeonLobby(e, q, start)
				if msg != "" || len(team) != 1 {
					return fmt.Errorf("solo gate %s", msg)
				}
				if msg = w.launchChallenge(team, false, false, start, 0, true); msg != "" {
					return fmt.Errorf("launch %s", msg)
				}
				r.mu.Lock()
				arena = r.dungeonSeats[1]
				r.mu.Unlock()
				return nil
			})
			callWorld(t, arena, func(w *World) error {
				d := w.dungeon
				if !d.solo || d.cfg.Seconds != 180 || d.cfg.Gold != 1750 || w.content.Dungeon.Seconds != 300 {
					return fmt.Errorf("solo config")
				}
				e := eventPlayer(w, "solo", 20, 10)
				e.AccountID = 1
				if ok, err := w.loadPlayerInto(e); !ok || err != nil {
					return fmt.Errorf("reconnect %v", err)
				}
				w.joinDungeon(e)
				if e.dungeonUsage.Used != 3 || e.dungeonUsage.Keystone != 4 || e.Gold != 5000 {
					return fmt.Errorf("wrong entry cost")
				}
				d.ends = start.Add(180 * time.Second)
				w.tickTraps(start.Add(7*time.Second), []*Entity{e, e})
				if d.affix.Name != "铁壁" || len(d.traps) != 9 {
					return fmt.Errorf("weekly lock/overlap %v", d.traps)
				}
				want := 5000
				finish := start.Add(time.Minute)
				switch outcome {
				case "clear":
					d.wave = len(d.cfg.Waves)
					d.remaining = 0
					want += 2100 + 1500
				case "timeout":
					finish = d.ends
				case "wipe":
					w.killPlayer(e, nil, finish)
				}
				tickDungeon(w, finish)
				tickDungeon(w, finish)
				saved, err := db.LoadPlayer(context.Background(), 1)
				if err != nil || !d.done || saved.Gold != want || saved.Achievements.Clears != 0 {
					return fmt.Errorf("settlement gold=%d want=%d err=%v", saved.Gold, want, err)
				}
				return nil
			})
		})
	}
}
