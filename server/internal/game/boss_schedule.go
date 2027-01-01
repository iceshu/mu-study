package game

import (
	"fmt"
	"sort"
	"sync"
	"time"

	"mirserver/internal/proto"
)

// Only the owning world reads its spawn groups. Share value copies, not
// entities, so login in another map never has to block on that world's loop.
type bossSchedule struct {
	mu   sync.Mutex
	rows map[string]proto.BossRow
}

// Only the live configured encounter is a warp target, never client coordinates.
func (w *World) contestDestination(req proto.TeleportReq) (proto.BossRow, string) {
	s := &w.realm.schedule
	s.mu.Lock()
	row := s.rows[req.BossID]
	s.mu.Unlock()
	if row.Calendar == nil || !row.Alive || row.Map != req.MapID || row.Calendar.EndMS <= time.Now().UnixMilli() {
		return proto.BossRow{}, "世界首领当前未开放"
	}
	return row, ""
}

func (s *bossSchedule) snapshot(spawned string) proto.BossSchedule {
	s.mu.Lock()
	defer s.mu.Unlock()
	p := proto.BossSchedule{ServerMS: time.Now().UnixMilli(), Spawned: spawned, Bosses: make([]proto.BossRow, 0, len(s.rows))}
	for _, row := range s.rows {
		p.Bosses = append(p.Bosses, row)
	}
	sort.Slice(p.Bosses, func(i, j int) bool {
		a, b := p.Bosses[i], p.Bosses[j]
		if a.World != b.World {
			return a.World
		}
		if a.TplID != b.TplID {
			return a.TplID < b.TplID
		}
		return a.ID < b.ID
	})
	return p
}

func (r *Realm) recordBoss(row proto.BossRow, initial bool) {
	row.MapName = r.defs[row.Map].Name
	if row.MapName == "" {
		row.MapName = row.Map
	}
	s := &r.schedule
	s.mu.Lock()
	if s.rows == nil {
		s.rows = make(map[string]proto.BossRow)
	}
	s.rows[row.ID] = row
	s.mu.Unlock()
	if initial {
		return
	}
	spawned := ""
	if row.Alive {
		spawned = row.ID
	}
	// Snapshot at delivery to avoid stale queued updates overwriting a
	// newer login snapshot or a concurrent transition from another map.
	for _, w := range r.allWorlds() {
		w.post(func(w *World) {
			if len(w.bySession) != 0 {
				w.sendAll(proto.CmdS2CBossSchedule, s.snapshot(spawned))
			}
		})
	}
}

func (w *World) syncBossGroup(i int, initial bool) {
	if w.realm == nil || w.instance {
		return
	}
	g := &w.spawns[i]
	tpl := w.content.Monsters[g.tplID]
	if !tpl.Boss && tpl.Rank != "boss" {
		return
	}
	row := proto.BossRow{ID: fmt.Sprintf("%s:%d", w.mapID, i), TplID: g.tplID, Name: tpl.Name, Map: w.mapID, X: g.x, Y: g.y, Alive: g.alive > 0}
	for _, at := range g.pending {
		if row.NextMS == 0 || at.UnixMilli() < row.NextMS {
			row.NextMS = at.UnixMilli()
		}
	}
	w.realm.recordBoss(row, initial)
}

// World bosses use fixed event cycles, not the monster template's cooldown.
func (d WorldBossDef) scheduleRow(next time.Time) proto.BossRow {
	row := proto.BossRow{ID: "world:" + d.ID, TplID: d.MonsterTpl, Name: d.Name, Map: d.Map, X: d.X, Y: d.Y, World: true, Alive: next.IsZero()}
	if !row.Alive {
		row.NextMS = next.UnixMilli()
	}
	return row
}
