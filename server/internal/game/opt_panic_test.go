package game

import (
	"bytes"
	"fmt"
	"log/slog"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"mirserver/internal/net"
)

func TestWorldLoopRecoversPanic(t *testing.T) {
	var logBuf bytes.Buffer
	log := slog.New(slog.NewTextHandler(&logBuf, &slog.HandlerOptions{Level: slog.LevelError}))
	w := NewWorld("newbie", loadNewbie(t), nil, log)
	t.Cleanup(func() { w.Stop() })
	db := newCountingPlayers()
	w.UseStore(db)

	var ticks atomic.Int64
	sess := &net.Session{}
	var heroID int64
	callWorld(t, w, func(w *World) error {
		hero := &Entity{
			ID: w.allocID(), Name: "panicker", Kind: "player",
			X: 32, Y: 32, AccountID: 9, SpawnIdx: -1,
		}
		initPlayer(hero)
		bindPlayer(w, hero, sess)
		heroID = hero.ID
		other := &Entity{
			ID: w.allocID(), Name: "bystander", Kind: "player",
			X: 33, Y: 32, AccountID: 10, SpawnIdx: -1,
		}
		initPlayer(other)
		w.entities[other.ID] = other
		w.grid.Add(other.ID, other.X, other.Y)
		w.OnTick = func(w *World, now time.Time) { ticks.Add(1) }
		return nil
	})

	panicked := make(chan struct{})
	w.post(func(w *World) {
		defer close(panicked)
		if e := w.playerOf(sess); e == nil || e.ID != heroID {
			panic("missing actor")
		}
		panic("injected boom")
	})
	select {
	case <-panicked:
	case <-time.After(5 * time.Second):
		t.Fatal("panic command did not finish")
	}

	continued := make(chan error, 1)
	w.post(func(w *World) {
		if _, ok := w.bySession[sess.ID()]; ok {
			continued <- fmt.Errorf("panicking player still bound")
			return
		}
		if w.entities[heroID] != nil {
			continued <- fmt.Errorf("panicking player still in world")
			return
		}
		found := false
		for _, e := range w.entities {
			if e != nil && e.AccountID == 10 {
				found = true
			}
		}
		if !found {
			continued <- fmt.Errorf("bystander missing")
			return
		}
		continued <- nil
	})
	select {
	case err := <-continued:
		if err != nil {
			t.Fatal(err)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("follow-up command timed out")
	}

	deadline := time.Now().Add(2 * time.Second)
	for ticks.Load() < 1 && time.Now().Before(deadline) {
		time.Sleep(20 * time.Millisecond)
	}
	if ticks.Load() < 1 {
		t.Fatal("tick did not continue after panic")
	}
	if db.saves() < 1 {
		t.Fatalf("expected panicked player save, got %d", db.saves())
	}
	logs := logBuf.String()
	if !strings.Contains(logs, "world panic") || !strings.Contains(logs, "injected boom") {
		t.Fatalf("missing panic log: %s", logs)
	}
	if !strings.Contains(logs, ".go:") {
		t.Fatalf("missing stack in log: %s", logs)
	}
}

func TestWorldPanicStormExits(t *testing.T) {
	w := newCombatWorld(t)
	db := newCountingPlayers()
	w.UseStore(db)

	var exitCode atomic.Int64
	exitCode.Store(-1)
	exited := make(chan int, 1)
	callWorld(t, w, func(w *World) error {
		w.exitFn = func(code int) {
			exitCode.Store(int64(code))
			select {
			case exited <- code:
			default:
			}
		}
		hero := &Entity{
			ID: w.allocID(), Name: "storm", Kind: "player",
			X: 32, Y: 32, AccountID: 11, SpawnIdx: -1,
		}
		initPlayer(hero)
		w.entities[hero.ID] = hero
		w.grid.Add(hero.ID, hero.X, hero.Y)
		return nil
	})

	for range 6 {
		done := make(chan struct{})
		w.post(func(w *World) {
			defer close(done)
			panic("storm")
		})
		select {
		case <-done:
		case <-exited:
		case <-time.After(5 * time.Second):
			t.Fatal("panic storm command stuck")
		}
	}

	select {
	case code := <-exited:
		if code != 1 {
			t.Fatalf("exit code %d", code)
		}
	case <-time.After(5 * time.Second):
		if exitCode.Load() != 1 {
			t.Fatalf("expected exit 1, got %d", exitCode.Load())
		}
	}
	if db.saves() < 1 {
		t.Fatalf("expected saveAllPlayers before exit, saves=%d", db.saves())
	}
}
