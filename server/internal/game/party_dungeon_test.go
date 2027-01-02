package game

import (
	"context"
	"fmt"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestPartyDungeonPriceScaling(t *testing.T) {
	c := loadTestContent(t).Dungeon
	now := time.Date(2026, 12, 29, 23, 59, 0, 0, shanghai)
	for used := 0; used < 4; used++ {
		free, fee := c.price(dailyDate(now), used, now)
		if free != max(0, 2-used) || used < 2 && fee != 0 || used >= 2 && fee != 5000 {
			t.Fatalf("visit %d: %d free, fee %d", used+1, free, fee)
		}
	}
	if free, fee := c.price(dailyDate(now), 3, now.Add(time.Minute)); free != 2 || fee != 0 {
		t.Fatal("day did not reset")
	}
	d := dungeonRun{cfg: c, size: 3, average: 21}
	m := d.scale(MonsterTpl{HP: 1000, Atk: 100, DamageMin: 50, DamageMax: 200})
	if m.HP != 2900 || m.Atk != 130 || m.DamageMin != 65 || m.DamageMax != 260 {
		t.Fatalf("bad scaling %+v", m)
	}
}

func TestPartyDungeonWaves(t *testing.T) {
	for _, outcome := range []string{"wipe", "timeout", "clear", "offline"} {
		t.Run(outcome, func(t *testing.T) {
			ctx := context.Background()
			db, err := store.OpenSQLite(ctx, t.TempDir()+"/party.db")
			if err != nil {
				t.Fatal(err)
			}
			t.Cleanup(func() { db.Close() })
			a, err := db.Create(ctx, "leader", "hash", 1)
			if err != nil {
				t.Fatal(err)
			}
			b, err := db.Create(ctx, "member", "hash", 1)
			if err != nil {
				t.Fatal(err)
			}
			r := eventRealmWithMail(t, db)
			arena, err := r.CreateInstance(kindDevilSquare, nil)
			if err != nil {
				t.Fatal(err)
			}
			callWorld(t, arena, func(w *World) error {
				now := time.Now()
				w.content.Gems.Dungeon = 100 // include guaranteed gem in overflow mail
				c := w.content.Dungeon
				d := &dungeonRun{cfg: c, affix: w.content.weeklyAffix(now), size: 2, average: 30, seats: map[int64]*Entity{a.ID: nil, b.ID: nil}, ends: now.Add(time.Minute)}
				w.dungeon = d
				w.OnKill = dungeonKill
				lead := eventPlayer(w, "leader", 20, 7)
				lead.AccountID = a.ID
				mate := eventPlayer(w, "member", 21, 7)
				mate.AccountID = b.ID
				fillBag(mate, 1)
				initial := mate.Gold
				mate.streak.Current = 1
				w.nextWave()
				w.killPlayer(mate, nil, now)
				w.tickRevive(now.Add(time.Minute))
				if !mate.Dead || !mate.ReviveAt.IsZero() {
					return fmt.Errorf("spectator auto-revived")
				}
				if len(w.snapshots([]int64{mate.ID})) != 0 {
					return fmt.Errorf("spectator still visible as a target")
				}
				if outcome == "wipe" || outcome == "timeout" {
					if outcome == "wipe" {
						w.killPlayer(lead, nil, now)
					} else {
						now = d.ends
					}
					tickDungeon(w, now)
					if rows, err := db.RushBoard(store.DungeonSpeed, dailyDate(hallMonday(now)), b.ID); err != nil || len(rows) != 0 {
						return fmt.Errorf("failed run ranked: %v %v", rows, err)
					}
					if !d.done || mate.streak.Current != 0 || mate.Gold != initial || lead.daily.Counts[1] != 0 {
						return fmt.Errorf("failure paid or not retired")
					}
					return nil
				}
				if outcome == "clear" {
					lead.HP, lead.MaxHP = 100, 100
					tickDungeon(w, now)
					wantTiles := 5
					if d.affix.Name == "铁壁" || d.affix.Name == "狂怒" {
						wantTiles = 9
					}
					if len(d.traps) != wantTiles || lead.HP != 100 {
						return fmt.Errorf("expected weekly warning: %+v", d.traps)
					}
					now = d.strikeAt
					tickDungeon(w, now)
					if lead.HP != 78 || len(d.traps) != 0 {
						return fmt.Errorf("trap damage: %d", lead.HP)
					}
					now = d.warnAt
					tickDungeon(w, now)
					lead.X += 3
					now = d.strikeAt
					tickDungeon(w, now)
					lead.X -= 3
					if lead.HP != 78 {
						return fmt.Errorf("dodge failed")
					}
				}
				if outcome == "offline" {
					delete(w.entities, mate.ID)
					w.disconnectDungeon(mate)
				}
				for i, v := range c.Waves {
					if d.wave != i+1 || d.remaining != v.Count {
						return fmt.Errorf("wrong wave %d", d.wave)
					}
					if i == len(c.Waves)-2 && (firstMonster(w, 13) != nil || firstMonster(w, 11) == nil || firstMonster(w, 11).Name != "守门将 · 黑熊") {
						return fmt.Errorf("gate bypassed")
					}
					for j := 0; j < v.Count; j++ {
						m := firstMonster(w, v.Mob)
						if m == nil || m.MaxHP != d.scale(w.content.Monsters[v.Mob]).HP*(100+d.affix.HP)/100 {
							return fmt.Errorf("bad spawn %d", v.Mob)
						}
						w.killMonster(m, lead, now)
					}
					tickDungeon(w, now)
					if i < len(c.Waves)-1 {
						if d.spawnAt.Sub(now) != 3*time.Second {
							return fmt.Errorf("missing warning")
						}
						now = d.spawnAt
						tickDungeon(w, now.Add(-time.Millisecond))
						if d.wave != i+1 || d.remaining != 0 {
							return fmt.Errorf("early spawn")
						}
						tickDungeon(w, now)
					}
					if mate.Dead || mate.HP <= 0 {
						return fmt.Errorf("wave did not revive")
					}
				}
				w.endDungeon("") // settlement must be idempotent
				rows, err := db.RushBoard(store.DungeonSpeed, dailyDate(hallMonday(now)), b.ID)
				if err != nil || len(rows) != 2 || rows[0].MS != now.Sub(d.ends.Add(-time.Duration(c.Seconds)*time.Second)).Milliseconds() || rows[1].MS != rows[0].MS {
					return fmt.Errorf("bad clear times: %v %v", rows, err)
				}
				if !d.done || mate.streak.Current != 2 || d.rating.Grade != "B" || mate.Gold != initial+250+w.content.Streak.First+c.Gold*(100+d.affix.Reward)/100 || mate.Exp != c.Exp*(100+d.affix.Reward)/100 || bagCount(lead, c.Item) != 1 || lead.daily.Counts[1] != 1 || mate.daily.Counts[1] != 1 {
					return fmt.Errorf("bad settlement done=%t gold=%d exp=%d bag=%d daily=%v %v", d.done, mate.Gold, mate.Exp, bagCount(lead, c.Item), lead.daily, mate.daily)
				}
				mails, err := db.ListMails(ctx, b.ID, 10)
				if err != nil || len(mails) != 1 || len(mails[0].Attachments) != 2 || mails[0].Attachments[0].TplID != c.Item || w.content.Items[mails[0].Attachments[1].TplID].Gem == nil {
					return fmt.Errorf("mail overflow %+v %v", mails, err)
				}
				saved, err := db.LoadPlayer(ctx, b.ID)
				if err != nil || saved.Streak != mate.streak || saved.Gold != mate.Gold || saved.MapID != "lorencia" {
					return fmt.Errorf("missing saved result %v", err)
				}
				return nil
			})
		})
	}
}
