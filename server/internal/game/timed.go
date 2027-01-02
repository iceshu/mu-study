package game

import (
	"fmt"
	"math/rand/v2"
	"strings"
	"sync/atomic"
	"time"
	_ "time/tzdata"

	"mirserver/internal/proto"
)

type timedSite struct {
	Map       string
	X, Y, Tpl int
}
type timedWindow struct{ start, end time.Duration }
type TimedDef struct {
	Kind, Name string
	Weekend    bool
	Windows    []string
	Sites      []timedSite
	periods    []timedWindow
}

func LoadTimed(path string) ([]TimedDef, error) {
	var f struct{ Timed []TimedDef }
	if err := readYAML(path, &f); err != nil {
		return nil, err
	}
	seen := map[string]bool{}
	for i := range f.Timed {
		d := &f.Timed[i]
		spawn := d.Kind == "rush" || d.Kind == "hunt"
		if seen[d.Kind] || d.Name == "" || (!spawn && d.Kind != "exp" && d.Kind != "loot") || spawn != (len(d.Sites) > 0) || d.Weekend == (len(d.Windows) > 0) {
			return nil, fmt.Errorf("invalid timed event %q", d.Kind)
		}
		seen[d.Kind] = true
		if err := d.parseWindows(); err != nil {
			return nil, err
		}
	}
	return f.Timed, nil
}

func (d *TimedDef) parseWindows() error {
	var last time.Duration
	for _, s := range d.Windows {
		a, b, _ := strings.Cut(s, "-")
		start, e1 := time.Parse("15:04", a)
		end, e2 := time.Parse("15:04", b)
		midnight := time.Date(0, 1, 1, 0, 0, 0, 0, time.UTC)
		p := timedWindow{start.Sub(midnight), end.Sub(midnight)}
		if e1 != nil || e2 != nil || p.start < last || p.end <= p.start {
			return fmt.Errorf("invalid or overlapping %s window %s", d.Kind, s)
		}
		last = p.end
		d.periods = append(d.periods, p)
	}
	return nil
}

// now is Shanghai civil time. Next always points at a future opening.
func (d TimedDef) row(now time.Time) proto.TimedRow {
	day := time.Date(now.Year(), now.Month(), now.Day(), 0, 0, 0, 0, now.Location())
	row := proto.TimedRow{Kind: d.Kind, Name: d.Name, Schedule: "每日  " + strings.Join(d.Windows, "  ")}
	if d.Weekend {
		row.Schedule = "北京时间  周六 00:00 — 周一 00:00"
		sat := day.AddDate(0, 0, -(int(now.Weekday())+1)%7)
		if now.Before(sat.AddDate(0, 0, 2)) {
			row.EndMS = sat.AddDate(0, 0, 2).UnixMilli()
		}
		row.NextMS = sat.AddDate(0, 0, 7).UnixMilli()
		return row
	}
	for _, p := range d.periods {
		if now.Before(day.Add(p.start)) {
			row.NextMS = day.Add(p.start).UnixMilli()
			return row
		}
		if now.Before(day.Add(p.end)) {
			row.EndMS = day.Add(p.end).UnixMilli()
		}
	}
	row.NextMS = day.AddDate(0, 0, 1).Add(d.periods[0].start).UnixMilli()
	return row
}

type timedManager struct {
	realm   *Realm
	zone    *time.Location
	defs    []TimedDef
	loot    *TimedDef
	minute  int64
	current atomic.Pointer[[]proto.TimedRow] // immutable after publication; accessed from all maps
}

func newTimedManager(r *Realm, defs []TimedDef) (*timedManager, error) {
	z, err := time.LoadLocation("Asia/Shanghai")
	if err != nil {
		return nil, err
	}
	for _, d := range defs {
		for _, s := range d.Sites {
			def, ok := r.defs[s.Map]
			if !ok || def.Instance || r.content == nil || !r.terrains[s.Map].IsWalkable(s.X, s.Y) || !(&World{safe: def.Safe}).validTimedSite(s, r.content, d.Kind) {
				return nil, fmt.Errorf("invalid %s site %+v", d.Kind, s)
			}
		}
	}
	m := &timedManager{realm: r, zone: z, defs: defs, minute: -1}
	for i := range defs {
		if defs[i].Kind == "loot" {
			m.loot = &defs[i]
		}
	}
	return m, nil
}
func (w *World) validTimedSite(s timedSite, c *Content, kind string) bool {
	t := c.Monsters[s.Tpl]
	return !w.inSafeZone(s.X, s.Y) && t.HP > 0 && ((kind == "rush" && t.Boss) || (kind == "hunt" && t.ID == "golden_goblin"))
}
func (m *timedManager) snapshot(now time.Time) proto.TimedSchedule {
	out := proto.TimedSchedule{ServerMS: now.UnixMilli()}
	if rows := m.current.Load(); rows != nil {
		out.Rows = *rows
	}
	return out
}

// A kill can precede the default world's minute tick on either boundary.
// Use the same immutable calendar, not the last broadcast, for settlement.
func (w *World) lootAt(now time.Time) int {
	if w.realm != nil {
		if m := w.realm.timed; m != nil && m.loot != nil && m.loot.row(now.In(m.zone)).EndMS != 0 {
			return 2
		}
	}
	return 1
}

func (w *World) timedMultiplier(kind string) int {
	if w.realm != nil && w.realm.timed != nil {
		if rows := w.realm.timed.current.Load(); rows != nil {
			for _, r := range *rows {
				if r.Kind == kind && r.EndMS != 0 {
					return 2
				}
			}
		}
	}
	return 1
}

// Default map loop is the only writer. Reconcile by window identity (not just
// active/inactive) so skipped ticks never replay missed waves.
func (m *timedManager) tick(now time.Time) []string {
	minute := now.Unix() / 60
	if minute == m.minute {
		return nil
	}
	m.minute = minute
	old := m.snapshot(now).Rows
	rows := make([]proto.TimedRow, len(m.defs))
	changed := old == nil
	var notices []string
	for i, d := range m.defs {
		row := d.row(now.In(m.zone))
		var prev proto.TimedRow
		if old != nil {
			prev = old[i]
		}
		if row.NextMS != prev.NextMS {
			changed = true
		}
		if row.EndMS == prev.EndMS {
			row.Location = prev.Location
		} else {
			changed = true
			if prev.EndMS != 0 {
				notices = append(notices, d.Name+"已结束")
				for _, s := range d.Sites {
					m.realm.World(s.Map).post(func(w *World) { w.clearTimed(d.Kind) })
				}
			}
			if row.EndMS != 0 {
				sites := d.Sites
				if d.Kind == "hunt" {
					sites = []timedSite{sites[rand.IntN(len(sites))]}
				}
				var places []string
				for _, s := range sites {
					places = append(places, fmt.Sprintf("%s (%d,%d)", m.realm.defs[s.Map].Name, s.X, s.Y))
					m.realm.World(s.Map).post(func(w *World) { w.spawnTimed(d.Kind, s) })
				}
				row.Location = strings.Join(places, " · ")
				notices = append(notices, strings.TrimSpace(d.Name+"已开启！ "+row.Location))
			}
		}
		rows[i] = row
	}
	if changed {
		m.current.Store(&rows)
		m.realm.broadcast(proto.CmdS2CTimed, m.snapshot(now))
		for _, text := range notices {
			m.realm.Announce(text, "event")
		}
	}
	return notices
}

func (w *World) spawnTimed(kind string, s timedSite) {
	if e := w.spawnMonster(s.Tpl, s.X, s.Y, -1, 6); e != nil {
		if w.timedMobs == nil {
			w.timedMobs = map[string][]int64{}
		}
		w.timedMobs[kind] = append(w.timedMobs[kind], e.ID)
	}
}
func (w *World) clearTimed(kind string) {
	for _, id := range w.timedMobs[kind] {
		w.despawnMonsterQuiet(w.entities[id])
	}
	delete(w.timedMobs, kind)
}
