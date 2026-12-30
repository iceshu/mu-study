package game

import (
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestBeastBattleAndLadder(t *testing.T) {
	m := store.Mounts{Owned: 8, Equipped: 4, Stars: [4]int{0, 0, 0, 10}}
	s := store.Sprites{Pets: store.Pets{Active: 1, Levels: [4]int{20}}}
	strong := makeBeast(3, "strong", m, s)
	if strong.Charge != 74 || strong.Strike != 64 {
		t.Fatal(strong)
	}
	m.ActiveCapture = 2
	m.Stable[0] = store.Capture{ID: 2, Skin: 1, Speed: 8, Defense: 1}
	s.Pets.Levels[0] = 1
	weak := makeBeast(1, "weak", m, s)
	if weak.Charge != 30 || weak.Mount != 1 || weak.Strike != 26 {
		t.Fatal(weak)
	}
	for seed := int64(0); seed < 20; seed++ {
		win, log := beastBattle(strong, weak, seed)
		lose, _ := beastBattle(weak, strong, seed)
		if !win || lose || strings.Count(log, "\n") != 3 {
			t.Fatal(seed, log)
		}
	}
	s.Expeditions[0].Agent = 1
	away := makeBeast(4, "away", m, s)
	leader := weak
	leader.account, leader.Points = 2, 100
	ladder := beastLadder([]rankCandidate{{Beast: strong}, {Beast: away}, {Beast: weak}, {Beast: leader}})
	if len(ladder) != 3 || ladder[0] != leader || ladder[1] != weak || ladder[2] != strong {
		t.Fatal(ladder)
	}
}

func TestBeastRewardsAndReplay(t *testing.T) {
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.content = loadTestContent(t)
	c := w.content.Beast
	if c.Daily != 5 || c.WinGold != 2000 || c.Gain != 24 {
		t.Fatal(c)
	}
	b := newRankBoard()
	w.realm = &Realm{ranks: b}
	e := &Entity{ID: 1, AccountID: 1, Name: "hero", Level: 60, Class: 1, Kind: "player"}
	w.recompute(e, true)
	e.mounts = store.Mounts{Owned: 8, Equipped: 4, Stars: [4]int{0, 0, 0, 10}}
	e.sprites.Pets = store.Pets{Active: 1, Levels: [4]int{20}}
	me := makeBeast(1, e.Name, e.mounts, e.sprites)
	b.beasts = []beastTeam{me}
	b.beastRanks = map[int64]int{1: 1}
	if r, rank, _ := w.beastMatch(e); r.ready() || rank != 1 {
		t.Fatal("self match", rank)
	}
	rival := beastTeam{2, "rival", 0, 1, 2, 26, 26}
	b.beasts = append(b.beasts, rival)
	now := time.Now()
	req := func(at time.Time) spriteRequest {
		state := w.beastState(e, at).(map[string]any)
		return spriteRequest{Action: "beast", ID: state["ticket"].(int), Level: state["serial"].(int)}
	}
	q := req(now)
	e.sprites.Pets.Active = 0
	if w.spriteAction(e, q) == "" {
		t.Fatal("missing pet")
	}
	e.sprites.Pets.Active = 1
	e.mounts.Stars[3]--
	if w.spriteAction(e, q) == "" {
		t.Fatal("stale lineup")
	}
	e.mounts.Stars[3]++
	w.players = failingBagStore{store.NewMemory()}
	if msg := w.spriteAction(e, q); msg != "保存失败，请重试" || e.Gold != 0 || e.sprites.Beast.Serial != 0 {
		t.Fatal("rollback", msg)
	}
	w.players = nil
	if msg := w.spriteAction(e, q); msg != "" {
		t.Fatal(msg)
	}
	if w.spriteAction(e, q) == "" {
		t.Fatal("duplicate")
	}
	for i := 1; i < c.Daily; i++ {
		if msg := w.beastDuel(e, req(now), now); msg != "" {
			t.Fatal(msg)
		}
	}
	if w.beastDuel(e, req(now), now) == "" || e.Gold != c.Daily*c.WinGold || e.sprites.Beast.Points != c.Daily*c.Gain {
		t.Fatal("cap", e.sprites.Beast)
	}
	var restored Entity
	w.applyPlayerData(&restored, w.snapshotPlayer(e))
	if restored.sprites.Beast != e.sprites.Beast || !strings.Contains(restored.sprites.Beast.Replay, "胜利") || restored.sprites.Arena.Serial != 0 {
		t.Fatal("persistence")
	}
	e.sprites.Beast.Points = 1
	e.sprites.Pets.Levels[0] = 1
	e.mounts = store.Mounts{Owned: 1, Equipped: 1}
	b.beasts[1].Strike = 124
	tomorrow := now.AddDate(0, 0, 1)
	if w.beastDuel(e, req(now), tomorrow) == "" || w.beastDuel(e, req(tomorrow), tomorrow) != "" || e.sprites.Beast.Points != 0 || e.sprites.Beast.Used != 1 || e.Gold != c.Daily*c.WinGold+c.LossGold {
		t.Fatal("day reset or floor", e.sprites.Beast)
	}
}
