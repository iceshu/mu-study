package game

import (
	"fmt"
	"testing"
	"time"

	"mirserver/internal/conf"
)

func TestBossScheduleGroup(t *testing.T) {
	maps, err := LoadMaps([]conf.MapDef{{ID: "noria", Name: "仙踪林", Path: "configs/maps/noria.tmj"}}, moduleRoot(t))
	if err != nil {
		t.Fatal(err)
	}
	c := loadTestContent(t)
	tpl := c.Monsters[13]
	tpl.Boss = false
	tpl.Rank = "boss"
	c.Monsters[13] = tpl
	r, err := NewRealm(RealmOptions{Maps: maps, DefaultMap: "noria", Content: c, Log: discardLog()})
	if err != nil {
		t.Fatal(err)
	}
	defer r.Stop()
	callWorld(t, r.World("noria"), func(w *World) error {
		p := r.schedule.snapshot("")
		if len(p.Bosses) != 1 || p.Bosses[0].TplID != 13 || !p.Bosses[0].Alive || p.Bosses[0].MapName != "仙踪林" || p.Spawned != "" {
			return fmt.Errorf("login: %+v", p)
		}
		now := time.Now()
		for _, e := range w.entities {
			if e.Kind == "monster" && e.TplID == 13 {
				w.killMonster(e, nil, now)
				break
			}
		}
		due := now.Add(secs(tpl.RespawnSec))
		w.tickRespawn(due.Add(-time.Millisecond))
		if row := r.schedule.snapshot("").Bosses[0]; row.Alive || row.NextMS != due.UnixMilli() {
			return fmt.Errorf("cooldown: %+v", row)
		}
		w.tickRespawn(due)
		if row := r.schedule.snapshot("").Bosses[0]; !row.Alive || row.NextMS != 0 || w.countTpl(13) != 1 {
			return fmt.Errorf("respawn: %+v", row)
		}
		return nil
	})
}

func TestBossScheduleWorldCycle(t *testing.T) {
	r := eventRealmWithMail(t, nil)
	d := WorldBossDef{ID: "test", MonsterTpl: 60, Map: "lorencia", X: 50, Y: 35, EverySec: 3600, OffsetSec: 30}
	origin := time.Now()
	first := origin.Add(secs(d.OffsetSec))
	m := newWorldBossManager(r, []WorldBossDef{d}, origin)
	if row := r.schedule.snapshot("").Bosses[0]; !row.World || row.Alive || row.NextMS != first.UnixMilli() {
		t.Fatalf("before: %+v", row)
	}
	m.tick(first)
	w := r.World(d.Map)
	callWorld(t, w, func(w *World) error {
		if !r.schedule.snapshot("").Bosses[0].Alive {
			return fmt.Errorf("not live")
		}
		w.OnKill = m.onKill
		w.killMonster(w.entities[m.runs[d.ID].mobID], nil, first.Add(time.Minute))
		return nil
	})
	next := first.Add(secs(d.EverySec))
	if row := r.schedule.snapshot("").Bosses[0]; row.Alive || row.NextMS != next.UnixMilli() {
		t.Fatalf("settled: %+v", row)
	}
	m.tick(next)
	m.tick(next.Add(secs(d.EverySec)))
	callWorld(t, w, func(w *World) error {
		if !r.schedule.snapshot("").Bosses[0].Alive || w.countTpl(60) != 1 {
			return fmt.Errorf("bad cycle rollover")
		}
		return nil
	})
}
