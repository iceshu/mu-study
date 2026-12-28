package game

import (
	"testing"

	"mirserver/internal/conf"
)

func newTestRealm(t *testing.T) *Realm {
	t.Helper()
	maps, err := LoadMaps([]conf.MapDef{
		{ID: "lorencia", Path: "configs/maps/lorencia.tmj"},
		{ID: "newbie", Path: "configs/maps/newbie.tmj"},
		{ID: "arena", Path: "configs/maps/newbie.tmj", Instance: true},
	}, moduleRoot(t))
	if err != nil {
		t.Fatal(err)
	}
	r, err := NewRealm(RealmOptions{Maps: maps, DefaultMap: "lorencia", Log: discardLog()})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(r.Stop)
	return r
}

// Entity ids travel with S2C_MapChange and key client views, so two worlds
// must never hand out the same id.
func TestRealmIDsAreUniqueAcrossWorlds(t *testing.T) {
	r := newTestRealm(t)
	seen := map[int64]string{}
	for range 3 {
		for _, id := range []string{"lorencia", "newbie"} {
			var got int64
			callWorld(t, r.World(id), func(w *World) error {
				got = w.allocID()
				return nil
			})
			if prev, dup := seen[got]; dup {
				t.Fatalf("id %d from %s and %s", got, prev, id)
			}
			seen[got] = id
		}
	}
	if _, ok := seen[firstEntityID]; !ok {
		t.Fatalf("first id %d not handed out: %v", firstEntityID, seen)
	}
}

// A player saved inside an event must log back into the home town spawn,
// never into an instance map that no longer exists.
func TestInstanceSavesHomeLocation(t *testing.T) {
	r := newTestRealm(t)
	if _, err := r.CreateInstance("lorencia", nil); err == nil {
		t.Fatal("shared map accepted as instance")
	}
	inst, err := r.CreateInstance("arena", nil)
	if err != nil {
		t.Fatal(err)
	}
	callWorld(t, inst, func(w *World) error {
		hero := &Entity{ID: w.allocID(), Name: "hero", Kind: "player", X: 33, Y: 32, AccountID: 7}
		initPlayer(hero)
		data := w.snapshotPlayer(hero)
		if data.MapID != "lorencia" || data.X != 50 || data.Y != 55 {
			t.Errorf("instance save %s %d,%d", data.MapID, data.X, data.Y)
		}
		return nil
	})
	callWorld(t, r.World("newbie"), func(w *World) error {
		hero := &Entity{ID: w.allocID(), Name: "hero", Kind: "player", X: 33, Y: 32, AccountID: 7}
		initPlayer(hero)
		if data := w.snapshotPlayer(hero); data.MapID != "newbie" || data.X != 33 {
			t.Errorf("shared save %s %d,%d", data.MapID, data.X, data.Y)
		}
		return nil
	})
	r.DestroyInstance(inst)
	if got := len(r.allWorlds()); got != 2 {
		t.Fatalf("worlds after destroy = %d", got)
	}
}

func TestTeleportTargetsSkipInstancesAndCurrent(t *testing.T) {
	r := newTestRealm(t)
	got := r.teleportTargets("lorencia")
	if len(got) != 1 || got[0].MapID != "newbie" {
		t.Fatalf("targets %+v", got)
	}
}
