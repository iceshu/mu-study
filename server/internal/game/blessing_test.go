package game

import (
	"context"
	"fmt"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestBlessingResetPreview(t *testing.T) {
	a := loadTestContent(t).Blessing
	var tree blessingTree
	now := time.Date(2026, 12, 30, 15, 59, 59, 0, time.UTC)
	e := &Entity{AccountID: 1}
	q := blessingRequest{"water", dailyDate(now), 0}
	before := tree.state(a, e, q, now)
	after := tree.state(a, e, q, now.Add(time.Second))
	if before["resetIn"] != 1 || before["used"] != 1 || after["resetIn"] != 86400 || after["used"] != 0 || after["bonus"] != 0 || after["total"] != 0 {
		t.Fatalf("midnight reset: %v -> %v", before, after)
	}
}

func TestBlessingWater(t *testing.T) {
	a := loadTestContent(t).Blessing
	now := time.Now()
	day := dailyDate(now)
	db, err := store.OpenSQLite(context.Background(), filepath.Join(t.TempDir(), "blessing.db"))
	if err != nil {
		t.Fatal(err)
	}
	var tree, restored blessingTree
	if err = tree.load(db, day); err != nil {
		t.Fatal(err)
	}
	e := &Entity{AccountID: 1}
	q := blessingRequest{"water", day, 0}
	tree.state(a, e, q, now)
	tree.state(a, e, q, now)
	if tree.total != 1 {
		t.Fatal("replay")
	}
	for i := 1; i <= 3; i++ {
		q.Used = i
		tree.state(a, e, q, now)
	}
	if err = restored.load(db, day); err != nil {
		t.Fatal(err)
	}
	if restored.used[1] != 3 || restored.total != 3 {
		t.Fatal("quota or persistence")
	}
	db.Close()
	q.Used = 0
	restored.state(a, &Entity{AccountID: 2}, q, now)
	if restored.total != 3 {
		t.Fatal("failed write counted")
	}
	restored.state(a, e, q, now.Add(24*time.Hour))
	if restored.total != 0 || restored.used[1] != 0 {
		t.Fatal("day reset or stale request")
	}
}

func TestBlessingStages(t *testing.T) {
	a := loadTestContent(t).Blessing
	var tree blessingTree
	now := time.Now()
	level := 0
	for i := 1; i <= 31; i++ {
		s := tree.state(a, &Entity{AccountID: int64(i)}, blessingRequest{"water", dailyDate(now), 0}, now)
		switch i {
		case 1, 6, 15, 30:
			level++
		}
		if s["total"] != min(i, 30) || s["level"] != level || s["bonus"] != level*5 {
			t.Fatalf("water %d: %v", i, s)
		}
	}
}

func TestBlessingGlobalBuff(t *testing.T) {
	r := newTestRealm(t)
	c := loadTestContent(t)
	now := time.Now()
	r.blessing.state(c.Blessing, &Entity{AccountID: 1}, blessingRequest{"water", dailyDate(now), 0}, now)
	for _, name := range []string{"lorencia", "newbie"} {
		callWorld(t, r.World(name), func(w *World) error {
			w.content = c
			e := socialPlayer(w, "other", 2, classMage, 50, 30, 30)
			w.shareExp(e, &Entity{X: 30, Y: 31}, 100)
			if e.Exp != 105 {
				return fmt.Errorf("global buff: %d", e.Exp)
			}
			return nil
		})
	}
	r.blessing.state(c.Blessing, &Entity{AccountID: 1}, blessingRequest{Action: "info"}, now.Add(24*time.Hour))
	if (&World{realm: r, content: c}).blessedExp(100) != 100 {
		t.Fatal("expired buff")
	}
}
