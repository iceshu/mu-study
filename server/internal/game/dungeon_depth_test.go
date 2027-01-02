package game

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestDungeonDepthConfig(t *testing.T) {
	c := loadTestContent(t)
	src, err := os.ReadFile(filepath.Join(moduleRoot(t), "configs", "party_dungeon.yaml"))
	if err != nil {
		t.Fatal(err)
	}
	path := filepath.Join(t.TempDir(), "party_dungeon.yaml")
	for _, tc := range []struct {
		from, to string
		valid    bool
	}{
		{"maxDepth: 20", "maxDepth: 101", false}, {"depthHP: 12", "depthHP: 0", false},
		{"chestGoldThreshold: 180", "chestGoldThreshold: 90", false}, {"chestMythicThreshold: 240", "chestMythicThreshold: 301", false},
		{"[150, 300, 500, 800]", "[150, 300, 500]", false}, {"[150, 300, 500, 800]", "[150, 300, 300, 800]", false},
		{"maxDepth: 20", "", true},
	} {
		c.Dungeon = DungeonConfig{}
		if err := os.WriteFile(path, []byte(strings.Replace(string(src), tc.from, tc.to, 1)), 0600); err != nil {
			t.Fatal(err)
		}
		if err := c.loadDungeon(path); (err == nil) != tc.valid {
			t.Errorf("%s -> %s: %v", tc.from, tc.to, err)
		}
	}
}

func TestDungeonChestBoundaries(t *testing.T) {
	c := loadTestContent(t).Dungeon
	for _, tc := range []struct {
		left int
		tier string
		gold int
	}{
		{0, "bronze", 300}, {89, "bronze", 300}, {90, "silver", 600}, {179, "silver", 600}, {180, "gold", 1000}, {239, "gold", 1000}, {240, "mythic", 1600}, {300, "mythic", 1600},
	} {
		s := proto.DungeonState{Depth: 2}
		c.chest(&s, tc.left)
		if s.ChestTier != tc.tier || s.ChestGold != tc.gold || !strings.Contains(s.RewardPreview, fmt.Sprint(tc.gold)) {
			t.Fatalf("%ds: %+v", tc.left, s)
		}
	}
	var normal proto.DungeonState
	c.chest(&normal, c.Seconds)
	if normal.ChestGold != 0 || normal.ChestTier != "" || normal.RewardPreview != "" {
		t.Fatal("normal run acquired chest")
	}
}

func TestDungeonDepthInvitationAndScaling(t *testing.T) {
	c := loadTestContent(t)
	now := time.Now()
	w := &World{content: c, realm: &Realm{parties: newPartyBook()}, mapID: "lorencia"}
	w.ids = &w.realm.ids
	a, b := &Entity{AccountID: 1}, &Entity{AccountID: 2}
	ma, mb := memberOf(a, w.mapID), memberOf(b, w.mapID)
	p := &party{leader: 1, members: []*partyMember{&ma, &mb}}
	w.realm.parties.byAccount[1], w.realm.parties.byAccount[2] = p, p
	for _, depth := range []int{-1, c.Dungeon.MaxDepth + 1} {
		w.dungeonLobby(a, proto.DungeonRequest{Action: "open", Depth: depth}, now)
		if p.check != nil || w.launchDungeonDepth([]*Entity{a, b}, false, false, now, depth) == "" {
			t.Fatalf("accepted depth %d", depth)
		}
	}
	if w.launchDungeonDepth(nil, true, false, now, 1) == "" || w.launchDungeonDepth(nil, false, true, now, 1) == "" {
		t.Fatal("depth in unsupported mode")
	}
	depth := c.Dungeon.MaxDepth
	w.dungeonLobby(a, proto.DungeonRequest{Action: "open", Depth: depth}, now)
	if p.check == nil || p.check.depth != depth {
		t.Fatal("max depth not accepted")
	}
	q := proto.DungeonRequest{Action: "confirm", Check: p.check.id}
	w.dungeonLobby(b, q, now)
	if len(p.check.fees) != 0 {
		t.Fatal("legacy confirmation accepted paid depth")
	}
	q.Depth = depth
	w.dungeonLobby(b, q, now)
	if _, ok := p.check.fees[2]; !ok {
		t.Fatal("depth confirmation missing")
	}
	q.Action = "start"
	q.Depth--
	if team, _ := w.dungeonLobby(a, q, now); len(team) > 0 || p.check == nil {
		t.Fatal("leader changed depth after consent")
	}
	d := dungeonRun{cfg: c.Dungeon, size: 2, average: 1, depth: 3}
	m := d.scale(MonsterTpl{HP: 1000, Atk: 100, DamageMin: 100, DamageMax: 200})
	if m.HP != 1910 || m.Atk != 129 || m.DamageMin != 129 || m.DamageMax != 258 {
		t.Fatalf("depth scaling %+v", m)
	}
}

func depthRealm(t *testing.T) (*Realm, *store.SQLiteStore) {
	t.Helper()
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, t.TempDir()+"/depth.db")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { db.Close() })
	for _, name := range []string{"lead", "mate"} {
		if _, err := db.Create(ctx, name, "hash", 1); err != nil {
			t.Fatal(err)
		}
	}
	return eventRealmWithMail(t, db), db
}

func TestDungeonAtomicEntry(t *testing.T) {
	r, db := depthRealm(t)
	ctx := context.Background()
	callWorld(t, r.World("lorencia"), func(w *World) error {
		now := time.Now()
		c := w.content.Dungeon
		for _, failure := range []string{"keys", "fee", "persist"} {
			team := []*Entity{{AccountID: 1}, {AccountID: 2}}
			for _, e := range team {
				initPlayer(e)
				e.Kind = "player"
				e.Gold = c.Fee
				e.dungeonUsage = store.TowerProgress{Day: dailyDate(now), Used: c.Free, Keystone: 3}
			}
			switch failure {
			case "keys":
				team[1].dungeonUsage.Keystone--
			case "fee":
				team[1].Gold--
			case "persist":
				team[1].AccountID = 999 // SQLite FK rejects the second INSERT after the first succeeds.
			}
			for _, e := range team {
				if e.AccountID != 999 {
					if err := db.SavePlayer(ctx, w.snapshotPlayer(e)); err != nil {
						return err
					}
				}
			}
			before := []Entity{*team[0], *team[1]}
			msg := w.launchDungeonDepth(team, false, false, now, 3)
			if msg == "" || failure == "persist" && !strings.Contains(msg, "保存失败") {
				return fmt.Errorf("%s unexpectedly returned %q", failure, msg)
			}
			for i, e := range team {
				old := before[i]
				if e.Gold != old.Gold || e.dungeonUsage != old.dungeonUsage || e.pass.XP != old.pass.XP || e.dirty != old.dirty {
					return fmt.Errorf("%s live debit %d", failure, i)
				}
				if e.AccountID == 999 {
					continue
				}
				saved, err := db.LoadPlayer(ctx, e.AccountID)
				if err != nil || saved.Gold != old.Gold || saved.Dungeon != old.dungeonUsage || saved.Pass.XP != old.pass.XP {
					return fmt.Errorf("%s persisted partial debit %d: %v", failure, i, err)
				}
			}
		}
		return nil
	})
}

func TestDungeonTimedPayout(t *testing.T) {
	for _, tc := range []struct {
		name  string
		left  time.Duration
		extra int
	}{
		{"mythic", 240 * time.Second, 1600}, {"gold", 240*time.Second - time.Nanosecond, 1000},
		{"silver", 180*time.Second - time.Nanosecond, 600}, {"bronze", time.Nanosecond, 300},
		{"timeout", 0, 0}, {"wipe", 260 * time.Second, 0},
	} {
		t.Run(tc.name, func(t *testing.T) {
			// Instance shutdown saves asynchronously; don't reuse its player rows.
			r, db := depthRealm(t)
			arena, err := r.CreateInstance(kindDevilSquare, nil)
			if err != nil {
				t.Fatal(err)
			}
			callWorld(t, arena, func(w *World) error {
				now := time.Now()
				c := w.content.Dungeon
				d := &dungeonRun{cfg: c, depth: 2, wave: len(c.Waves), size: 2, average: 30, ends: now.Add(tc.left), seats: map[int64]*Entity{1: nil, 2: nil}}
				w.dungeon = d
				team := []*Entity{eventPlayer(w, "lead", 20, 7), eventPlayer(w, "mate", 21, 7)}
				for i, e := range team {
					e.AccountID = int64(i + 1)
					e.Dead = tc.name == "wipe"
					e.Gold = 100
					w.savePlayer(e)
				}
				tickDungeon(w, now)
				w.endDungeon("")
				want := 100
				if tc.extra > 0 {
					want += c.Gold + w.content.Streak.First + d.rating.Gold + tc.extra
				}
				for _, e := range team {
					saved, err := db.LoadPlayer(context.Background(), e.AccountID)
					if !d.done || err != nil || e.Gold != want || saved.Gold != want || (saved.Achievements.Clears == 1) != (tc.extra > 0) {
						return fmt.Errorf("%s id=%d live=%d saved=%d want=%d clears=%d err=%v", tc.name, e.AccountID, e.Gold, saved.Gold, want, saved.Achievements.Clears, err)
					}
				}
				return nil
			})
		})
	}
}

func TestDungeonDepthLaunchWeekLockAndReconnect(t *testing.T) {
	r, db := depthRealm(t)
	ctx := context.Background()
	start := time.Date(2026, 1, 11, 23, 59, 59, 0, shanghai)
	var arena *World
	callWorld(t, r.World("lorencia"), func(w *World) error {
		team := []*Entity{{AccountID: 1}, {AccountID: 2}}
		for _, e := range team {
			initPlayer(e)
			e.Kind = "player"
			e.Gold = 10000
			e.Level = 30
		}
		team[0].dungeonUsage = store.TowerProgress{Day: dailyDate(start), Used: 2, Keystone: 4}
		team[1].dungeonUsage = store.TowerProgress{Day: dailyDate(start.Add(-24 * time.Hour)), Used: 5, Keystone: 0}
		// Nil sessions exercise the disconnected handoff path, leaving two reserved seats.
		if msg := w.launchDungeonDepth(team, false, false, start, 3); msg != "" {
			return fmt.Errorf("launch: %s", msg)
		}
		if msg := w.launchDungeonDepth(team, false, false, start, 1); msg != "队员已在副本中" {
			return fmt.Errorf("replayed start: %q", msg)
		}
		r.mu.Lock()
		arena = r.dungeonSeats[1]
		r.mu.Unlock()
		if arena == nil {
			return fmt.Errorf("missing instance")
		}
		return nil
	})
	callWorld(t, arena, func(w *World) error {
		d := w.dungeon
		locked := w.content.weeklyAffix(start)
		monday := start.Add(time.Second)
		if d.depth != 3 || d.affix != locked || locked == w.content.weeklyAffix(monday) {
			return fmt.Errorf("wrong weekly lock")
		}
		d.ends = start.Add(time.Duration(d.cfg.Seconds) * time.Second)
		tickDungeon(w, monday)
		base := w.content.Monsters[d.cfg.Waves[0].Mob]
		if got, want := w.towerStats(base), affixStats(d.scale(base), locked); got.HP != want.HP || got.Atk != want.Atk || d.affix != locked {
			return fmt.Errorf("stats changed at Monday reset")
		}
		for i := 0; i < 2; i++ {
			e := eventPlayer(w, "lead", 20, 7)
			e.AccountID = 1
			if ok, err := w.loadPlayerInto(e); !ok || err != nil {
				return fmt.Errorf("reload: %v", err)
			}
			w.joinDungeon(e)
			if e.Gold != 5000 || e.dungeonUsage.Used != 3 || e.dungeonUsage.Keystone != 1 || d.seats[1] != nil {
				return fmt.Errorf("bad rejoin %+v gold %d", e.dungeonUsage, e.Gold)
			}
			if i == 0 {
				delete(w.entities, e.ID)
				w.grid.Remove(e.ID)
				w.disconnectDungeon(e)
			}
		}
		if e := d.seats[2]; e == nil || e.Gold != 10000 || e.dungeonUsage.Used != 1 || e.dungeonUsage.Keystone != 17 {
			return fmt.Errorf("daily reset/charge failed")
		}
		d.wave = len(d.cfg.Waves)
		d.remaining = 0
		finish := d.ends.Add(-180 * time.Second)
		tickDungeon(w, finish)
		tickDungeon(w, finish)
		w.endDungeon("")
		if !d.done || d.hasSeat(1) || d.elapsed != 120 {
			return fmt.Errorf("run still open")
		}
		for id, initial := range map[int64]int{1: 5000, 2: 10000} {
			saved, err := db.LoadPlayer(ctx, id)
			want := initial + w.content.Streak.First + d.cfg.Gold*(100+locked.Reward)/100 + 750 + 1500
			if err != nil || saved.Gold != want || saved.Achievements.Clears != 1 {
				return fmt.Errorf("%d settlement: gold=%d want=%d clears=%d err=%v", id, saved.Gold, want, saved.Achievements.Clears, err)
			}
		}
		return nil
	})
}
