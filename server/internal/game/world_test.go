package game

import (
	"fmt"
	"io"
	"log/slog"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	gamemap "mirserver/internal/game/map"
)

func TestAdvanceRespectsSpeed(t *testing.T) {
	e := &Entity{
		X: 32, Y: 32, Speed: tilePerSec,
		Path: []Point{{X: 32, Y: 32}, {X: 33, Y: 32}},
	}
	e.advance(0.05)
	e.advance(0.07) // 0.12s < 1/8s, still on the start tile
	if e.X != 32 || e.Y != 32 {
		t.Fatalf("arrived before min time at %d,%d", e.X, e.Y)
	}
	e.advance(0.02) // 0.14s > 0.125s
	if e.X != 33 || e.Y != 32 {
		t.Fatalf("pos %d,%d frac=%v idx=%d", e.X, e.Y, e.frac, e.PathIdx)
	}
}

// Other clients pick the player sprite from AOI; without class every remote mage/elf rendered as a warrior.
// Wings tplId is forwarded as-is (gen1 401-403 and gen2 411-413).
func TestSnapshotsCarryPlayerClass(t *testing.T) {
	w := newCombatWorld(t)
	callWorld(t, w, func(w *World) error {
		mage := &Entity{
			ID: 901, Kind: "player", Class: classMage, Name: "m", X: 10, Y: 10,
			Equip: map[string]Item{"wings": {TplID: 411, Count: 1}},
		}
		spider := &Entity{ID: 902, Kind: "monster", Class: 0, TplID: 1, X: 11, Y: 10}
		w.entities[mage.ID] = mage
		w.entities[spider.ID] = spider
		snaps := w.snapshots([]int64{mage.ID, spider.ID})
		if len(snaps) != 2 || snaps[0].Class != classMage || snaps[1].Class != 0 {
			return fmt.Errorf("snapshots %+v", snaps)
		}
		if snaps[0].Wings != 411 || snaps[1].Wings != 0 {
			return fmt.Errorf("wings %+v", snaps)
		}
		return nil
	})
}

func TestValidateAndRateLimit(t *testing.T) {
	m := loadNewbie(t)
	now := time.Now()

	wall := &Entity{X: 32, Y: 32, Speed: tilePerSec}
	bad := []Point{{X: 32, Y: 32}, {X: 31, Y: 32}, {X: 30, Y: 32}, {X: 29, Y: 32}, {X: 28, Y: 32}}
	ok, msg := wall.acceptMove(m, bad, now)
	if ok || msg != "invalid path" || wall.X != 32 || wall.Y != 32 || wall.Path != nil {
		t.Fatalf("wall ok=%v msg=%s x=%d path=%v", ok, msg, wall.X, wall.Path)
	}

	gap := &Entity{X: 32, Y: 32}
	if _, msg := gap.acceptMove(m, []Point{{X: 32, Y: 32}, {X: 34, Y: 32}}, now); msg != "invalid path" {
		t.Fatalf("gap msg=%s", msg)
	}
	far := &Entity{X: 32, Y: 32}
	if _, msg := far.acceptMove(m, []Point{{X: 40, Y: 32}, {X: 41, Y: 32}}, now); msg != "invalid path" {
		t.Fatalf("far msg=%s", msg)
	}
	empty := &Entity{X: 32, Y: 32}
	if _, msg := empty.acceptMove(m, nil, now); msg != "invalid path" {
		t.Fatalf("empty msg=%s", msg)
	}
	tooLong := &Entity{X: 32, Y: 32}
	if _, msg := tooLong.acceptMove(m, make([]Point, 65), now); msg != "invalid path" {
		t.Fatalf("long msg=%s", msg)
	}

	legal := []Point{{X: 32, Y: 32}, {X: 33, Y: 32}, {X: 34, Y: 32}, {X: 35, Y: 32}}
	mover := &Entity{X: 32, Y: 32}
	if ok, msg := mover.acceptMove(m, legal, now); !ok || msg != "ok" {
		t.Fatalf("legal ok=%v msg=%s", ok, msg)
	}
	if len(mover.Path) != len(legal) || mover.Path[3].X != 35 {
		t.Fatalf("path = %+v", mover.Path)
	}
	// 网络抖动会把几条请求挤在一起到：桶里的 moveBurst 个都放行，再多才拒。
	for i := 1; i < moveBurst; i++ {
		if ok, msg := mover.acceptMove(m, legal, now); !ok {
			t.Fatalf("burst #%d rejected: %s", i, msg)
		}
	}
	before := append([]Point(nil), mover.Path...)
	if ok, msg := mover.acceptMove(m, legal, now); ok || msg != "move too frequent" {
		t.Fatalf("rate ok=%v msg=%s", ok, msg)
	}
	if len(mover.Path) != len(before) || mover.Path[len(before)-1] != before[len(before)-1] {
		t.Fatal("rejected move replaced the path")
	}
	if ok, msg := mover.acceptMove(m, legal, now.Add(moveMinInterval)); !ok || msg != "ok" {
		t.Fatalf("after refill ok=%v msg=%s", ok, msg)
	}
}

// 客户端走在服务端前面：上一步还没走到（位置只在 100ms tick 上推进），下一步就到了。
// 以前按「当前格」校验，下一步离当前格两格，被判 invalid path，客户端被拉回一格。
func TestMoveContinuesFromStepInFlight(t *testing.T) {
	m := loadNewbie(t)
	now := time.Now()
	e := &Entity{X: 32, Y: 32}
	if ok, msg := e.acceptMove(m, []Point{{X: 33, Y: 32}}, now); !ok {
		t.Fatalf("first step: %s", msg)
	}
	e.advance(0.1) // 一个 tick：走了 0.8 格，还站在 (32,32)
	if e.X != 32 || e.frac <= 0 {
		t.Fatalf("expected mid-step at 32, got x=%d frac=%v", e.X, e.frac)
	}
	progress := e.frac
	// 客户端已经预测到 (33,32)，从那里发下一步 (34,32)。
	if ok, msg := e.acceptMove(m, []Point{{X: 34, Y: 32}}, now.Add(125*time.Millisecond)); !ok {
		t.Fatalf("continuation rejected: %s", msg)
	}
	if e.frac != progress || len(e.Path) != 2 || e.Path[0] != (Point{X: 33, Y: 32}) || e.Path[1] != (Point{X: 34, Y: 32}) {
		t.Fatalf("expected [33 34] keeping progress %v, got path=%v frac=%v", progress, e.Path, e.frac)
	}
	// 速度不变：两格要 0.25s，这里总共只给 0.2s，不能已经到 34。
	e.advance(0.1)
	if e.X == 34 {
		t.Fatal("splicing made the entity faster")
	}
	e.advance(0.1)
	if e.X != 34 || e.Y != 32 {
		t.Fatalf("expected to arrive at 34, got %d,%d", e.X, e.Y)
	}
	// 再往后接一步也行；但跳格（不相邻）照样拒绝。
	if ok, msg := e.acceptMove(m, []Point{{X: 36, Y: 32}}, now.Add(500*time.Millisecond)); ok || msg != "invalid path" {
		t.Fatalf("gap accepted: ok=%v msg=%s", ok, msg)
	}
}

func TestChatRateAndLength(t *testing.T) {
	e := &Entity{}
	now := time.Now()
	if !e.acceptChat("hi", now) {
		t.Fatal("first chat")
	}
	if e.acceptChat("hi2", now.Add(500*time.Millisecond)) {
		t.Fatal("second chat inside the window")
	}
	if !e.acceptChat("hi3", now.Add(time.Second)) {
		t.Fatal("chat after 1s")
	}
	if e.acceptChat("", now.Add(3*time.Second)) {
		t.Fatal("empty chat")
	}
	if e.acceptChat(strings.Repeat("你", 141), now.Add(4*time.Second)) {
		t.Fatal("141 runes")
	}
	if !e.acceptChat(strings.Repeat("a", 140), now.Add(5*time.Second)) {
		t.Fatal("140 runes")
	}
}

func TestTickCrossCellUpdatesAOI(t *testing.T) {
	w := NewWorld("newbie", loadNewbie(t), nil, discardLog())
	defer w.Stop()

	type result struct {
		x, y int
		saw  bool
	}
	resCh := make(chan result, 1)
	w.post(func(w *World) {
		path := make([]Point, 0, 17)
		for x := 8; x <= 24; x++ {
			path = append(path, Point{X: x, Y: 8})
		}
		a := &Entity{ID: w.allocID(), X: 8, Y: 8, Speed: tilePerSec, Path: path}
		b := &Entity{ID: w.allocID(), X: 40, Y: 8, Speed: tilePerSec}
		w.entities[a.ID] = a
		w.entities[b.ID] = b
		w.grid.Add(a.ID, a.X, a.Y)
		w.grid.Add(b.ID, b.X, b.Y)
		w.tick(3)
		saw := false
		for _, id := range w.grid.Neighbors9(a.X, a.Y) {
			if id == b.ID {
				saw = true
			}
		}
		resCh <- result{x: a.X, y: a.Y, saw: saw}
	})
	select {
	case got := <-resCh:
		if got.x != 24 || got.y != 8 || !got.saw {
			t.Fatalf("after tick %+v", got)
		}
	case <-time.After(2 * time.Second):
		t.Fatal("world did not run the tick")
	}
}

func TestFirstEntityID(t *testing.T) {
	w := NewWorld("newbie", loadNewbie(t), nil, discardLog())
	defer w.Stop()
	if got := w.allocID(); got != firstEntityID {
		t.Fatalf("first id %d", got)
	}
	if got := w.allocID(); got != firstEntityID+1 {
		t.Fatalf("second id %d", got)
	}
}

func discardLog() *slog.Logger {
	return slog.New(slog.NewTextHandler(io.Discard, nil))
}

func newLorenciaWorld(t *testing.T) *World {
	t.Helper()
	m, err := gamemap.Load(filepath.Join(moduleRoot(t), "configs", "maps", "lorencia.tmj"))
	if err != nil {
		t.Fatal(err)
	}
	w := NewWorld("lorencia", m, nil, discardLog())
	w.rnd = alwaysLow
	t.Cleanup(func() { w.Stop() })
	content := loadTestContent(t)
	if err := w.UseContent(content); err != nil {
		t.Fatal(err)
	}
	return w
}

func loadNewbie(t *testing.T) *gamemap.Map {
	t.Helper()
	m, err := gamemap.Load(filepath.Join(moduleRoot(t), "configs", "maps", "newbie.tmj"))
	if err != nil {
		t.Fatal(err)
	}
	return m
}

func moduleRoot(t *testing.T) string {
	t.Helper()
	dir, err := os.Getwd()
	if err != nil {
		t.Fatal(err)
	}
	for {
		if _, err := os.Stat(filepath.Join(dir, "go.mod")); err == nil {
			return dir
		}
		parent := filepath.Dir(dir)
		if parent == dir {
			t.Fatal("go.mod not found")
		}
		dir = parent
	}
}
