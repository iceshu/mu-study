package game

import (
	"fmt"
	"maps"
	"os"
	"path/filepath"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type invasionTier struct{ Points, Item, Count int }
type invasionConfig struct {
	Offset, Every, Interval, Duration, X, Y int
	Waves                                   []struct{ Tpl, Count int }
	Tiers                                   []invasionTier
}

func (c *Content) loadInvasion(dir string) error {
	path := filepath.Join(dir, "invasion.yaml")
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	d := &c.Invasion
	if err := readYAML(path, d); err != nil {
		return err
	}
	if d.Offset < 0 || d.Interval < 1 || d.Duration >= d.Every || d.Every > 86400 || d.Interval > d.Duration || len(d.Waves) < 2 || len(d.Waves) > 10 || (len(d.Waves)-1)*d.Interval >= d.Duration || len(d.Tiers) == 0 {
		return fmt.Errorf("invasion.yaml: invalid schedule or empty tiers")
	}
	for i, v := range d.Waves {
		m := c.Monsters[v.Tpl]
		last := i == len(d.Waves)-1
		if m.HP <= 0 || m.Static || v.Count < 1 || v.Count > 50 || m.Boss != last || (last && v.Count != 1) {
			return fmt.Errorf("invasion.yaml: invalid wave %d", i+1)
		}
	}
	prev := 0
	for _, t := range d.Tiers {
		if t.Points <= prev || t.Count < 1 || t.Count > c.Items[t.Item].Stack {
			return fmt.Errorf("invasion.yaml: invalid tier %d", t.Points)
		}
		prev = t.Points
	}
	return nil
}

// Owned exclusively by the shared Lorencia world loop. Account IDs survive
// transfers and reconnects; the entity allowlist never includes ambient mobs.
type invasionRun struct {
	def                 invasionConfig
	start, nextPush     time.Time
	wave, total, points int
	alive               map[int64]bool
	scores              map[int64]int
}

func (w *World) tickInvasion(now time.Time) {
	if w.mapID != "lorencia" || w.instance || w.content == nil {
		return
	}
	r := w.invasion
	if r == nil {
		d := w.content.Invasion
		if d.Every == 0 {
			return
		}
		r = &invasionRun{def: d, start: now.Add(secs(d.Offset))}
		w.invasion = r
	}
	d := r.def
	if now.Before(r.start) {
		return
	}
	if now.Sub(r.start) >= secs(d.Duration) {
		if r.wave > 0 {
			w.finishInvasion()
			if now.Before(r.start) {
				return
			}
		}
		// Skip missed windows without replaying spawns or paying a second time.
		period := secs(d.Every)
		r.start = r.start.Add((now.Sub(r.start) / period) * period)
		if now.Sub(r.start) >= secs(d.Duration) {
			r.start = r.start.Add(period)
			return
		}
	}
	if r.wave == 0 {
		r.alive = map[int64]bool{}
		r.scores = map[int64]int{}
	}
	for r.wave < len(d.Waves) && now.Sub(r.start) >= secs(r.wave*d.Interval) {
		v := d.Waves[r.wave]
		r.wave++
		name := "入侵·" + w.content.Monsters[v.Tpl].Name
		for i := 0; i < v.Count; i++ {
			x, y, ok := w.randomWalkable(d.X, d.Y, 3)
			if !ok {
				break
			}
			if mob := w.spawnNamedMonster(v.Tpl, x, y, -1, 3, name); mob != nil {
				r.alive[mob.ID] = true
				r.total++
			}
		}
		w.announce(fmt.Sprintf("勇者大陆南门 (%d,%d) · 第%d波 %s 来袭！", d.X, d.Y, r.wave, name), "event")
		r.nextPush = now
	}
	if r.wave == len(d.Waves) && len(r.alive) == 0 {
		w.finishInvasion()
		return
	}
	if !now.Before(r.nextPush) {
		r.nextPush = now.Add(time.Second)
		w.pushInvasion(map[string]any{"active": true, "wave": r.wave, "waves": len(d.Waves), "x": d.X, "y": d.Y, "left": len(r.alive), "total": r.total, "points": r.points, "seconds": int((secs(d.Duration) - now.Sub(r.start) + time.Second - 1) / time.Second)}, maps.Clone(r.scores))
	}
}

func (r *invasionRun) hit(a, m *Entity, amount int, now time.Time) {
	if r == nil || !r.alive[m.ID] || a == nil || a.Kind != "player" || a.AccountID <= 0 || amount <= 0 || now.Sub(r.start) >= secs(r.def.Duration) {
		return
	}
	n := min(amount, m.HP)
	r.scores[a.AccountID] += n
	r.points += n
}

func (w *World) pushInvasion(state map[string]any, scores map[int64]int) {
	if w.realm == nil {
		return
	}
	for _, world := range w.realm.allWorlds() {
		world.post(func(dst *World) {
			for _, id := range dst.bySession {
				if e := dst.entities[id]; e != nil {
					msg := maps.Clone(state)
					msg["mine"] = scores[e.AccountID]
					dst.send(e, proto.CmdS2CInvasion, 0, msg)
				}
			}
		})
	}
}

func (w *World) finishInvasion() {
	r := w.invasion
	if r == nil || r.wave == 0 {
		return
	}
	run := *r
	// Retire before any side effects, including mail insertion.
	*r = invasionRun{def: run.def, start: run.start.Add(secs(run.def.Every))}
	for id := range run.alive {
		w.despawnMonsterQuiet(w.entities[id])
	}
	w.pushInvasion(map[string]any{"active": false}, nil)
	w.announce(fmt.Sprintf("怪物入侵结束 · 全服贡献 %d，达标奖励请查收邮件。", run.points), "event")
	online := make(map[int64]*Entity, len(w.bySession))
	for _, id := range w.bySession {
		if e := w.entities[id]; e != nil {
			online[e.AccountID] = e
		}
	}
	for account, score := range run.scores {
		for i := len(run.def.Tiers) - 1; i >= 0; i-- {
			t := run.def.Tiers[i]
			if score < t.Points {
				continue
			}
			hero := online[account]
			if hero == nil {
				hero = &Entity{AccountID: account}
			}
			w.sendSystemMail(hero, fmt.Sprintf("怪物入侵 · %d档奖励", i+1), fmt.Sprintf("勇者大陆守卫战贡献 %d 点。", score), []store.MailAttachment{{TplID: t.Item, Count: t.Count}})
			break
		}
	}
}
