package game

import (
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestSpriteArenaBattle(t *testing.T) {
	me, enemy := spriteMirror{Level: 20, Stage: 3, Quality: 3}, spriteMirror{Level: 1}
	win, log := spriteBattle(me, enemy, 42)
	again, replay := spriteBattle(me, enemy, 42)
	if !win || win != again || replay != log || strings.Count(log, "\n") != 5 || !strings.Contains(log, "反击") {
		t.Fatal(log)
	}
	if win, _ := spriteBattle(enemy, me, 42); win {
		t.Fatal("weak attacker won")
	}
}

func TestSpriteArenaLadderAndRewards(t *testing.T) {
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	c := w.content.SpriteArena
	if c.WinGold != 1500 || c.LossGold != 300 || c.Daily != 5 {
		t.Fatal(c)
	}
	b := newRankBoard()
	w.realm = &Realm{ranks: b}
	e := &Entity{ID: 1, AccountID: 1, Name: "hero", Level: 60, Class: 1, Kind: "player"}
	w.recompute(e, true)
	e.sprites = store.Sprites{Active: 1, Levels: [4]int{20}}
	me := makeMirror(1, e.Name, e.sprites)
	b.mirrors = []spriteMirror{me}
	if m, _, _ := w.spriteMatch(e); m.ID != 0 {
		t.Fatal("self match")
	}
	rival := spriteMirror{account: 2, Name: "rival", ID: 2, Level: 1, Points: 21}
	b.mirrors = spriteLadder([]rankCandidate{{Mirror: me}, {}, {Mirror: rival}})
	if len(b.mirrors) != 2 || b.mirrors[0] != rival {
		t.Fatal(b.mirrors)
	}
	q := spriteRequest{Action: "duel", ID: rival.ticket()}
	w.players = failingBagStore{store.NewMemory()}
	if msg := w.spriteAction(e, q); msg != "保存失败，请重试" || e.Gold != 0 || e.sprites.Arena.Serial != 0 {
		t.Fatal("rollback", msg)
	}
	w.players = nil
	if msg := w.spriteAction(e, q); msg != "" {
		t.Fatal(msg)
	}
	if w.spriteAction(e, q) == "" {
		t.Fatal("duplicate accepted")
	}
	now := time.Now()
	for i := 1; i < c.Daily; i++ {
		q.Level = i
		if msg := w.spriteDuel(e, q, now); msg != "" {
			t.Fatal(msg)
		}
	}
	q.Level = c.Daily
	if w.spriteDuel(e, q, now) == "" || e.Gold != c.Daily*c.WinGold || e.sprites.Arena.Points != c.Daily*c.Gain {
		t.Fatal("cap/rewards", e.sprites.Arena)
	}
	var restored Entity
	w.applyPlayerData(&restored, w.snapshotPlayer(e))
	if restored.sprites.Arena != e.sprites.Arena || !strings.Contains(restored.sprites.Arena.Replay, "胜利") {
		t.Fatal("replay persistence")
	}
	e.sprites.Levels[0] = 1
	e.sprites.Arena.Points = 2
	b.mirrors[0].Level = 20
	tomorrow := now.AddDate(0, 0, 1)
	if w.spriteDuel(e, q, tomorrow) == "" {
		t.Fatal("stale mirror")
	}
	q.ID = b.mirrors[0].ticket()
	if w.spriteDuel(e, q, tomorrow) != "" || e.sprites.Arena.Points != 0 || e.sprites.Arena.Used != 1 || e.Gold != c.Daily*c.WinGold+c.LossGold {
		t.Fatal("reset/floor", e.sprites.Arena)
	}
}
