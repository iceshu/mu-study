package game

import (
	"context"
	"fmt"
	"testing"
	"time"

	"mirserver/internal/store"
)

func pvpFixture(t *testing.T) (*World, []*Entity, func()) {
	b, reopen := friendFixture(t, 5)
	w := &World{players: b.db, content: loadTestContent(t), log: discardLog(), entities: map[int64]*Entity{}}
	var players []*Entity
	for i := 1; i <= 5; i++ {
		id := int64(i)
		e := &Entity{Kind: "player", ID: id, AccountID: id, Name: fmt.Sprintf("user%d", i), Class: 1, Level: 10, HP: 100, MaxHP: 100, Gold: 5000, Atk: 120 - i*20, DmgMin: 120 - i*20, PKCount: 1}
		players = append(players, e)
		w.entities[id] = e
	}
	return w, players, func() { w.players = reopen().db }
}
func TestOpenContracts(t *testing.T) {
	w, p, restart := pvpFixture(t)
	ctx := context.Background()
	now := time.Date(2027, 2, 1, 12, 0, 0, 0, shanghai)
	act := func(i int, a, name string, id int64, gold int) []store.Contract {
		t.Helper()
		out := w.pvpBoard(p[i], pvpRequest{Board: "contracts", Action: a, Target: name, Gold: gold, ID: id}, now)
		rows, ok := out["rows"].([]store.Contract)
		if !ok {
			t.Fatal(out)
		}
		return rows
	}
	for _, name := range []string{"user1", "nobody"} {
		if len(act(0, "post", name, 0, 1000)) != 0 {
			t.Fatal(name)
		}
	}
	for _, gold := range []int{-1000, 0, 999, 5001} {
		act(0, "post", "user2", 0, gold)
	}
	id := act(0, "post", "user2", 0, 2000)[0].ID
	act(0, "post", "user2", 0, 2000)
	act(3, "post", "user2", 0, 1000)
	if p[0].Gold != 3000 || p[3].Gold != 5000 {
		t.Fatal("escrow")
	}
	restart()
	saved, err := w.players.(*store.SQLiteStore).LoadPlayer(ctx, 1)
	if err != nil || saved.Gold != 3000 {
		t.Fatal(saved.Gold, err)
	}
	for _, i := range []int{0, 1} {
		if act(i, "accept", "", id, 0)[0].State != "available" {
			t.Fatal("self")
		}
	}
	act(2, "accept", "", id, 0)
	act(3, "accept", "", id, 0)
	act(2, "claim", "", id, 0)
	w.instance = true
	w.notePlayerKill(p[2], p[1], now)
	w.instance = false
	w.notePlayerKill(p[3], p[1], now)
	w.notePlayerKill(p[2], p[4], now)
	if act(2, "info", "", 0, 0)[0].State != "accepted" {
		t.Fatal("wrong kill")
	}
	w.notePlayerKill(p[2], p[1], now)
	restart()
	if act(2, "info", "", 0, 0)[0].Action != "claim" {
		t.Fatal("missing progress")
	}
	for range 2 {
		if act(2, "claim", "", id, 99999)[0].State != "claimed" {
			t.Fatal("claim")
		}
	}
	act(0, "post", "user4", 0, 1000)
	now = now.Add(24 * time.Hour)
	for range 2 {
		if len(act(0, "info", "", 0, 0)) != 0 {
			t.Fatal("expiry")
		}
	}
	for id, gold := range map[int64]int{1: 1000, 3: 2000} {
		m, err := w.players.(*store.SQLiteStore).ListMails(ctx, id, 10)
		if err != nil || len(m) != 1 || m[0].Attachments[0].Gold != gold {
			t.Fatal(m, err)
		}
	}
}

func TestCupRecovery(t *testing.T) {
	w, p, restart := pvpFixture(t)
	start := time.Date(2027, 2, 1, 12, 0, 0, 0, shanghai)
	act := func(i int, a string, offset int) map[string]any {
		return w.pvpBoard(p[i], pvpRequest{Board: "cup", ID: start.Unix(), Action: a}, start.Add(time.Duration(offset)*time.Second))
	}
	act(0, "join", -90)
	act(0, "join", -85)
	if len(act(0, "leave", -80)["names"].([]string)) != 0 {
		t.Fatal("leave")
	}
	for i := range p {
		act(i, "join", -60)
	}
	p[0].Atk, p[0].DmgMin = 1, 1
	w.entities = nil
	restart()
	board := act(4, "join", 0)
	if board["status"] != "观战" || len(board["names"].([]string)) != 4 || len(board["matches"].([]store.CupMatch)) != 2 {
		t.Fatal(board)
	}
	if act(1, "info", 29)["status"] != "已淘汰" {
		t.Fatal("elimination")
	}
	restart()
	for range 2 {
		board = act(0, "info", 30)
		log := board["matches"].([]store.CupMatch)
		if board["status"] != "冠军" || len(log) != 3 || log[2].A != "user1" || log[2].B != "user3" || len(log[2].Rounds) < 2 {
			t.Fatal(board)
		}
	}
	m, err := w.players.(*store.SQLiteStore).ListMails(context.Background(), 1, 10)
	if err != nil || len(m) != 1 || m[0].Attachments[0].Gold != 3000 {
		t.Fatal(m, err)
	}
	if w.duelSeasonBoard(1, start)["me"].(craftPlace).Count != 2 {
		t.Fatal("season replay")
	}
	start = start.Add(5 * time.Minute)
	if len(act(0, "join", -60)["names"].([]string)) != 0 {
		t.Fatal("daily cap")
	}
	act(4, "join", -60)
	if act(4, "info", 0)["status"] != "已退还次数" {
		t.Fatal("timeout")
	}
	start = start.Add(5 * time.Minute)
	if act(4, "join", -60)["status"] != "已报名" {
		t.Fatal("timeout locked")
	}
}

func TestLadderInfoCursor(t *testing.T) {
	w, _, restart := pvpFixture(t)
	db := w.players.(*store.SQLiteStore)
	l := w.content.Ladder
	for id := int64(1); id <= 2; id++ {
		if err := db.ArenaSnapshot(store.PlayerData{AccountID: id}, "2027-02-01"); err != nil {
			t.Fatal(err)
		}
	}
	match := func(fn func(*store.LadderProgress)) {
		_, err := db.ArenaScore(1, 2, func(int, int) int { return 16 }, "2027-02", fn, false)
		if err != nil {
			t.Fatal(err)
		}
	}
	match(func(p *store.LadderProgress) {
		*p = store.LadderProgress{Score: 19, Peak: 199, Promoting: true, Wins: 1, Losses: 1, LastDay: 1}
	})
	info := func(day int) store.LadderProgress {
		p, err := db.ProjectLadder("2027-02", 1, func(p store.LadderProgress) store.LadderProgress { return l.project(p, day) })
		if err != nil {
			t.Fatal(err)
		}
		return p
	}
	if info(4).Score != 19 || info(5).Score != 11 {
		t.Fatal("grace boundary")
	}
	restart()
	db = w.players.(*store.SQLiteStore)
	p := info(6)
	if info(6) != p || p.Score != 3 || p.Peak != 199 || p.Wins+p.Losses != 0 || p.Promoting || p.LastDay != 1 {
		t.Fatal(p)
	}
	s := l.state(p, time.Date(2027, 2, 6, 0, 0, 0, 0, shanghai))
	if s.NextDecay != 7 || s.NextLoss != 3 {
		t.Fatal(s)
	}
	if info(8).Score != 0 {
		t.Fatal("floor")
	}
	match(func(p *store.LadderProgress) { l.play(p, 8, true) })
	if info(11).Score != l.Win || info(12).Score != l.Win-l.Decay {
		t.Fatal("restart grace")
	}
	p = info(12)
	p.LastDay = 27
	if l.state(p, time.Date(2027, 2, 28, 0, 0, 0, 0, shanghai)).NextDecay != 0 {
		t.Fatal("cross-month debit")
	}
}
