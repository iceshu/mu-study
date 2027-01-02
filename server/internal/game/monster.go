package game

import (
	"fmt"
	"math/rand"
	"sort"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

// aiState is the monster brain. aggro is the frame a target is acquired;
// the same tick then chases or swings.
type aiState int

const (
	aiIdle aiState = iota
	aiAggro
	aiChase
	aiAttack
	aiReturn
)

const idleStepEvery = 2 * time.Second
const idleStepJitter = 1500 * time.Millisecond // intervals in [0.5s, 3.5s]

// Drop is a ground item. It is not an AOI entity; viewers learn about it
// from 1019/1020 around its tile. Level and Exc travel with dropped gear,
// and Luck marks whether the drop carries the lucky flag.
type Drop struct {
	roll    *lootRoll
	passed  bool
	Pity    int
	Reforge *store.ReforgeState
	ID      int64
	TplID   int
	Count   int
	Level   int
	Exc     []string
	Luck    bool
	X       int
	Y       int
	Expire  time.Time
}

type spawnGroup struct {
	tplID   int
	x       int
	y       int
	count   int
	radius  int
	alive   int
	pending []time.Time
}

// UseContent installs the catalog and fills every spawn point.
// It blocks until the world goroutine has finished the initial spawn.
func (w *World) UseContent(c *Content) error {
	if w == nil {
		return fmt.Errorf("nil world")
	}
	errCh := make(chan error, 1)
	w.post(func(w *World) {
		errCh <- w.applyContent(c)
	})
	select {
	case err := <-errCh:
		return err
	case <-w.quit:
		return fmt.Errorf("world stopped")
	}
}

// applyContent keeps only this map's spawn groups and villagers.
func (w *World) applyContent(c *Content) error {
	if c == nil {
		return fmt.Errorf("nil content")
	}
	w.content = c
	if w.war != nil {
		return nil
	}
	w.spawns = nil
	for _, s := range c.Spawns {
		if s.Map != w.mapID {
			continue
		}
		w.spawns = append(w.spawns, spawnGroup{
			tplID: s.TplID, x: s.X, y: s.Y, count: s.Count, radius: s.Radius,
		})
		i := len(w.spawns) - 1
		for range s.Count {
			if !w.spawnOne(i) {
				return fmt.Errorf("spawn tpl %d at %d,%d failed", s.TplID, s.X, s.Y)
			}
			w.spawns[i].alive++
		}
		w.syncBossGroup(i, true)
	}
	if err := w.spawnNPCs(); err != nil {
		return err
	}
	w.spawnGuards()
	w.log.Info("spawns ready", "groups", len(w.spawns), "alive", w.countMonsters())
	return nil
}

func (w *World) spawnGuards() {
	if w == nil || w.mapID != "lorencia" {
		return
	}
	posts := [][2]int{
		{49, 63},
		{51, 63},
		{41, 54},
		{58, 54},
		{50, 46},
	}
	for _, p := range posts {
		if w.terrain != nil && !w.IsWalkable(p[0], p[1]) {
			continue
		}
		g := &Entity{
			ID:           w.allocID(),
			Name:         "皇家卫兵",
			X:            p[0],
			Y:            p[1],
			HomeX:        p[0],
			HomeY:        p[1],
			Speed:        5,
			Kind:         "guard",
			HP:           5000,
			MaxHP:        5000,
			Atk:          45,
			Def:          50,
			Invulnerable: true,
		}
		w.entities[g.ID] = g
		w.grid.Add(g.ID, g.X, g.Y)
		w.broadcastSpawn(g)
	}
}

func (w *World) spawnNPCs() error {
	if w == nil || w.content == nil {
		return nil
	}
	npcs := w.content.SnapshotNPCs()
	ids := make([]int, 0, len(npcs))
	for id := range npcs {
		ids = append(ids, id)
	}
	sort.Ints(ids)
	for _, id := range ids {
		n := npcs[id]
		if n.Map != w.mapID {
			continue
		}
		if w.terrain == nil || !w.terrain.IsWalkable(n.X, n.Y) {
			return fmt.Errorf("npc %d tile %d,%d is not walkable", n.ID, n.X, n.Y)
		}
		w.addNPC(n)
	}
	return nil
}

func (w *World) countMonsters() int {
	n := 0
	for _, e := range w.entities {
		if e != nil && e.Kind == "monster" && !e.Dead {
			n++
		}
	}
	return n
}

func (w *World) countTpl(tpl int) int {
	n := 0
	for _, e := range w.entities {
		if e != nil && e.Kind == "monster" && !e.Dead && e.TplID == tpl {
			n++
		}
	}
	return n
}

func (w *World) spawnOne(idx int) bool {
	if w == nil || w.content == nil || idx < 0 || idx >= len(w.spawns) {
		return false
	}
	g := w.spawns[idx]
	x, y, ok := w.randomWalkable(g.x, g.y, g.radius)
	if !ok {
		return false
	}
	return w.spawnMonster(g.tplID, x, y, idx, g.radius) != nil
}

// spawnMonster puts one monster on (x, y) and shows it around. spawnIdx -1
// means no spawn group owns it (event waves): it never respawns.
func (w *World) spawnMonster(tplID, x, y, spawnIdx, roam int) *Entity {
	return w.spawnNamedMonster(tplID, x, y, spawnIdx, roam, "")
}

func (w *World) spawnNamedMonster(tplID, x, y, spawnIdx, roam int, name string) *Entity {
	return w.spawnWithOwner(tplID, x, y, spawnIdx, roam, name, nil)
}

func (w *World) spawnWithOwner(tplID, x, y, spawnIdx, roam int, name string, owner *Entity) *Entity {
	tpl, ok := w.content.Monsters[tplID]
	if !ok || tpl.HP <= 0 {
		return nil
	}
	if name != "" {
		tpl.Name = name
	}
	tpl = w.towerStats(tpl)
	e := &Entity{
		ID:       w.allocID(),
		Name:     tpl.Name,
		X:        x,
		Y:        y,
		Speed:    float64(tpl.Speed),
		Kind:     "monster",
		TplID:    tpl.TplID,
		HP:       tpl.HP,
		MaxHP:    tpl.HP,
		Atk:      tpl.Atk,
		Def:      tpl.Def,
		HomeX:    x,
		HomeY:    y,
		SpawnIdx: spawnIdx,
		Roam:     roam,
		AI:       aiIdle,
	}
	if owner != nil {
		e.bossOwner = owner.ID
		e.MaxHP = max(1, owner.MaxHP/30)
		e.HP = e.MaxHP
		e.Atk = max(1, owner.Atk/2)
		e.TargetID = owner.TargetID
	}
	if roam > 0 {
		// Stagger first roam so co-spawned packs do not step in lockstep.
		ms := int(idleStepEvery / time.Millisecond)
		if ms < 1 {
			ms = 1
		}
		e.NextIdle = time.Now().Add(time.Duration(w.rollIntn(ms)+1) * time.Millisecond)
	}
	w.entities[e.ID] = e
	w.grid.Add(e.ID, x, y)
	w.broadcastSpawn(e)
	return e
}

func (w *World) broadcastSpawn(e *Entity) {
	if e == nil {
		return
	}
	msg := proto.AOISpawn{Entities: w.snapshots([]int64{e.ID})}
	for _, id := range w.grid.Neighbors9(e.X, e.Y) {
		if id == e.ID {
			continue
		}
		w.sendID(id, proto.CmdS2CAOIspawn, 0, msg)
	}
}

func (w *World) randomWalkable(x, y, radius int) (int, int, bool) {
	if radius < 0 {
		radius = 0
	}
	cands := make([]Point, 0, (radius*2+1)*(radius*2+1))
	for dy := -radius; dy <= radius; dy++ {
		for dx := -radius; dx <= radius; dx++ {
			nx, ny := x+dx, y+dy
			if w.terrain != nil && w.IsWalkable(nx, ny) && !w.inSafeZone(nx, ny) {
				cands = append(cands, Point{X: nx, Y: ny})
			}
		}
	}
	if len(cands) == 0 {
		return 0, 0, false
	}
	p := cands[rand.Intn(len(cands))]
	return p.X, p.Y, true
}

func (w *World) tickRespawn(now time.Time) {
	for i := range w.spawns {
		g := &w.spawns[i]
		if len(g.pending) == 0 {
			continue
		}
		before := g.alive
		pending := g.pending
		g.pending = nil
		for _, at := range pending {
			if now.Before(at) {
				g.pending = append(g.pending, at)
				continue
			}
			if w.spawnOne(i) {
				g.alive++
				continue
			}
			g.pending = append(g.pending, now.Add(time.Second))
		}
		if before == 0 && g.alive > 0 {
			w.syncBossGroup(i, false)
		}
	}
}

func (w *World) tickAI(now time.Time) {
	if w.content == nil {
		return
	}
	ids := make([]int64, 0, len(w.entities))
	for id, e := range w.entities {
		if e != nil && e.Kind == "monster" && !e.Dead {
			ids = append(ids, id)
		}
	}
	for _, id := range ids {
		e := w.entities[id]
		if e == nil || e.Dead {
			continue
		}
		w.tickMonster(e, now)
	}
	w.tickGuards(now)
}

func (w *World) tickGuards(now time.Time) {
	guardIDs := make([]int64, 0, 8)
	for id, e := range w.entities {
		if e != nil && e.Kind == "guard" && !e.Dead {
			guardIDs = append(guardIDs, id)
		}
	}
	for _, gid := range guardIDs {
		g := w.entities[gid]
		if g == nil || g.Dead {
			continue
		}
		w.tickGuard(g, now)
	}
}

func (w *World) guardCanStrike(g, m *Entity, guardSight int) bool {
	if g == nil || m == nil || m.Kind != "monster" || m.Dead || m.HP <= 0 {
		return false
	}
	if chebyshevXY(g.HomeX, g.HomeY, m.X, m.Y) > guardSight {
		return false
	}
	// Never kill-steal wild monsters chasing a player or returning to spawn;
	// only strike unengaged intruders inside / at the city safe-zone perimeter.
	if m.TargetID != 0 || m.AI == aiReturn {
		return false
	}
	return w.inSafeZone(m.X, m.Y)
}

func (w *World) tickGuard(g *Entity, now time.Time) {
	const guardSight = 2
	const guardPostLeash = 1
	var target *Entity
	if g.TargetID != 0 {
		m := w.entities[g.TargetID]
		if w.guardCanStrike(g, m, guardSight) {
			target = m
		} else {
			g.TargetID = 0
		}
	}
	if target == nil {
		bestD := guardSight + 1
		for _, m := range w.entities {
			if !w.guardCanStrike(g, m, guardSight) {
				continue
			}
			d := chebyshevXY(g.HomeX, g.HomeY, m.X, m.Y)
			if d < bestD {
				target = m
				bestD = d
			}
		}
		if target != nil {
			g.TargetID = target.ID
		}
	}
	if target == nil {
		if (g.X != g.HomeX || g.Y != g.HomeY) && g.PathIdx >= len(g.Path) {
			if w.terrain != nil {
				if path, ok := w.terrain.FindPath(g.X, g.Y, g.HomeX, g.HomeY); ok && len(path) >= 2 {
					w.setMovePath(g, path)
					return
				}
			}
			w.relocate(g, g.HomeX, g.HomeY)
		}
		return
	}
	dist := chebyshevXY(g.X, g.Y, target.X, target.Y)
	if dist <= 2 {
		if len(g.Path) > 0 {
			g.Path = nil
			g.PathIdx = 0
			g.frac = 0
		}
		if g.LastAttack.IsZero() || now.Sub(g.LastAttack) >= 1100*time.Millisecond {
			g.LastAttack = now
			dmg := 22 + w.rollIntn(12)
			w.applyDamage(g, target, 0, dmg, now, false, false)
		}
		return
	}
	if g.PathIdx < len(g.Path) {
		return
	}
	best := Point{X: g.X, Y: g.Y}
	bestD := dist
	found := false
	for _, d := range stepDirs {
		nx, ny := g.X+d[0], g.Y+d[1]
		if w.terrain == nil || !w.IsWalkable(nx, ny) || !w.inSafeZone(nx, ny) {
			continue
		}
		if chebyshevXY(nx, ny, g.HomeX, g.HomeY) > guardPostLeash {
			continue
		}
		nd := chebyshevXY(nx, ny, target.X, target.Y)
		if nd < bestD {
			best = Point{X: nx, Y: ny}
			bestD = nd
			found = true
		}
	}
	if found {
		w.setMovePath(g, []Point{{X: g.X, Y: g.Y}, best})
	}
}

func (w *World) tickMonster(e *Entity, now time.Time) {
	if e == nil || w.content == nil {
		return
	}
	if e.wildSkin != 0 {
		return
	}
	tpl, ok := w.content.Monsters[e.TplID]
	if !e.guardianUntil.IsZero() && !now.Before(e.guardianUntil) {
		w.despawnMonsterQuiet(e)
		return
	}
	if e.escortRaider {
		return
	} // stationed at the cart; tickEscorts resolves attacks
	w.tickPetrifyGaze(e, tpl.PetrifyGaze, now)
	// Training dummies (no damage, or aggro 0) never acquire a target.
	if !ok || !monsterFights(tpl) {
		return
	}
	if e.AI == aiReturn {
		w.tickReturn(e, now)
		return
	}
	var target *Entity
	if e.TargetID != 0 {
		target = w.entities[e.TargetID]
		if target == nil || target.Kind != "player" || target.Dead || target.HP <= 0 || w.inSafeZone(target.X, target.Y) || w.inSafeZone(e.X, e.Y) {
			w.startReturn(e)
			return
		}
	} else {
		target = w.nearestPlayer(e, tpl.AggroRange)
		if target == nil {
			w.tickIdle(e, now)
			return
		}
		e.TargetID = target.ID
		e.AI = aiAggro
		e.Path = nil
		e.PathIdx = 0
		e.frac = 0
	}
	if w.trial == nil && chebyshevXY(target.X, target.Y, e.HomeX, e.HomeY) > leashTiles {
		w.startReturn(e)
		return
	}
	if tpl.Boss && w.tickBossCast(e, target, now) {
		return
	}
	dist := chebyshevXY(e.X, e.Y, target.X, target.Y)
	if tpl.SlamRadius > 0 && tpl.SlamWindupSec > 0 && (tpl.Boss || tpl.Rank == "elite") {
		if !e.aiSlamReady.IsZero() && !now.Before(e.aiSlamReady) {
			e.aiSlamReady = time.Time{}
			w.monsterSlam(e, target, tpl, now)
			return
		}
		if e.aiSlamReady.IsZero() && dist <= max(2, tpl.SlamRadius+1) {
			e.aiSlamReady = now.Add(time.Duration(tpl.SlamWindupSec * float64(time.Second)))
			return
		}
	}
	if tpl.Ranged && tpl.KiteDistance > 0 && dist <= tpl.KiteDistance {
		w.kiteStep(e, target)
		return
	}
	if tpl.FleeHPPercent > 0 && e.MaxHP > 0 && e.HP*100 <= e.MaxHP*tpl.FleeHPPercent {
		if e.aiFleeUntil.IsZero() {
			d := tpl.FleeSeconds
			if d <= 0 {
				d = 2
			}
			e.aiFleeUntil = now.Add(time.Duration(d * float64(time.Second)))
		}
		if now.Before(e.aiFleeUntil) {
			w.fleeStep(e, target)
			return
		}
		e.aiFleeUntil = time.Time{}
	}
	if dist <= 1 {
		e.AI = aiAttack
		if len(e.Path) > 0 {
			e.Path = nil
			e.PathIdx = 0
			e.frac = 0
		}
		interval := monsterAttackEvery
		if e.frenzied || (e.bossCast != nil && e.bossCast.phase == 3) {
			interval = interval * 3 / 4
		}
		if e.LastAttack.IsZero() || now.Sub(e.LastAttack) >= interval {
			e.LastAttack = now
			w.monsterSwing(e, target, now)
		}
		return
	}
	e.AI = aiChase
	w.chaseStep(e, target)
}

func (w *World) nearestPlayer(from *Entity, rng int) *Entity {
	if from == nil || rng <= 0 {
		return nil
	}
	var best *Entity
	bestD := rng + 1
	for _, p := range w.entities {
		if p == nil || p.Kind != "player" || p.Dead || p.HP <= 0 || w.inSafeZone(p.X, p.Y) {
			continue
		}
		d := chebyshevXY(from.X, from.Y, p.X, p.Y)
		if d <= rng && d < bestD {
			best = p
			bestD = d
		}
	}
	return best
}

func (w *World) aggro(m *Entity, attacker *Entity) {
	if m == nil || m.Kind != "monster" || m.Dead || w.content == nil {
		return
	}
	tpl, ok := w.content.Monsters[m.TplID]
	if !ok || !monsterFights(tpl) {
		return
	}
	if attacker == nil || attacker.Kind != "player" || attacker.Dead || attacker.HP <= 0 || w.inSafeZone(attacker.X, attacker.Y) {
		return
	}
	m.TargetID = attacker.ID
	if tpl.PackAggroRange > 0 {
		for _, ally := range w.entities {
			if ally == nil || ally == m || ally.Kind != "monster" || ally.Dead || ally.TplID != m.TplID || ally.TargetID != 0 {
				continue
			}
			if chebyshevXY(m.X, m.Y, ally.X, ally.Y) <= tpl.PackAggroRange {
				ally.TargetID = attacker.ID
				ally.AI = aiAggro
			}
		}
	}
	if m.AI == aiReturn || m.AI == aiIdle {
		m.AI = aiAggro
		m.Path = nil
		m.PathIdx = 0
		m.frac = 0
	}
}

func (w *World) kiteStep(e, target *Entity) {
	if e == nil || target == nil || e.PathIdx < len(e.Path) {
		return
	}
	best := Point{X: e.X, Y: e.Y}
	bestD := chebyshevXY(e.X, e.Y, target.X, target.Y)
	for _, d := range stepDirs {
		nx, ny := e.X+d[0], e.Y+d[1]
		if !w.canStep(e.X, e.Y, nx, ny) {
			continue
		}
		nd := chebyshevXY(nx, ny, target.X, target.Y)
		if nd > bestD {
			best = Point{nx, ny}
			bestD = nd
		}
	}
	if best.X != e.X || best.Y != e.Y {
		w.setMovePath(e, []Point{{X: e.X, Y: e.Y}, best})
	}
}

func (w *World) fleeStep(e, target *Entity) {
	if e == nil || target == nil || e.PathIdx < len(e.Path) {
		return
	}
	best := Point{X: e.X, Y: e.Y}
	bestD := chebyshevXY(e.X, e.Y, target.X, target.Y)
	for _, d := range stepDirs {
		nx, ny := e.X+d[0], e.Y+d[1]
		if !w.canStep(e.X, e.Y, nx, ny) {
			continue
		}
		nd := chebyshevXY(nx, ny, target.X, target.Y)
		if nd > bestD {
			best = Point{nx, ny}
			bestD = nd
		}
	}
	if best.X != e.X || best.Y != e.Y {
		w.setMovePath(e, []Point{{X: e.X, Y: e.Y}, best})
	}
}

func (w *World) monsterSlam(e, target *Entity, tpl MonsterTpl, now time.Time) {
	if e == nil || tpl.SlamRadius <= 0 {
		return
	}
	for _, victim := range w.entities {
		if victim == nil || victim.Kind != "player" || victim.Dead || victim.HP <= 0 {
			continue
		}
		if chebyshevXY(e.X, e.Y, victim.X, victim.Y) <= tpl.SlamRadius {
			dmg := tpl.SlamDamage
			if dmg <= 0 {
				dmg = max(1, e.Atk)
			}
			w.applyDamage(e, victim, 0, dmg, now, false)
		}
	}
	if tpl.SlamCooldownSec > 0 {
		e.aiSlamReady = now.Add(time.Duration(tpl.SlamCooldownSec * float64(time.Second)))
	}
}

func (w *World) tickIdle(e *Entity, now time.Time) {
	if e == nil || e.Roam <= 0 || e.Speed <= 0 {
		return
	}
	if e.PathIdx < len(e.Path) {
		return
	}
	if !e.NextIdle.IsZero() && now.Before(e.NextIdle) {
		return
	}
	e.NextIdle = w.nextIdleAt(now)
	cands := make([]Point, 0, 8)
	for _, d := range stepDirs {
		nx, ny := e.X+d[0], e.Y+d[1]
		if !w.canStep(e.X, e.Y, nx, ny) {
			continue
		}
		if chebyshevXY(nx, ny, e.HomeX, e.HomeY) > e.Roam {
			continue
		}
		cands = append(cands, Point{X: nx, Y: ny})
	}
	if len(cands) == 0 {
		return
	}
	next := cands[w.rollIntn(len(cands))]
	w.setMovePath(e, []Point{{X: e.X, Y: e.Y}, next})
}
func (w *World) nextIdleAt(now time.Time) time.Time {
	// Base 2s ±1.5s so packmates rarely share the same step clock.
	jitter := idleStepJitter
	if jitter < 0 {
		jitter = 0
	}
	ms := int(jitter / time.Millisecond)
	offset := time.Duration(0)
	if ms > 0 {
		offset = time.Duration(w.rollIntn(2*ms+1)-ms) * time.Millisecond
	}
	wait := idleStepEvery + offset
	if wait < 500*time.Millisecond {
		wait = 500 * time.Millisecond
	}
	return now.Add(wait)
}

func (w *World) tickReturn(e *Entity, now time.Time) {
	if e == nil {
		return
	}
	if e.PathIdx < len(e.Path) {
		return
	}
	if e.X == e.HomeX && e.Y == e.HomeY {
		if w.contest == nil || w.contest.mob != e {
			e.HP = e.MaxHP
		}
		e.AI = aiIdle
		e.TargetID = 0
		e.Path = nil
		// Re-enter roam on a fresh per-entity clock, not the pack's old beat.
		e.NextIdle = w.nextIdleAt(now)
		return
	}
	w.startReturn(e)
}

func (w *World) startReturn(e *Entity) {
	if e == nil {
		return
	}
	w.endBossCast(e)
	e.AI = aiReturn
	e.TargetID = 0
	// Resetting contest HP would allow farming damage by leashing.
	if w.contest == nil || w.contest.mob != e {
		e.HP = e.MaxHP
	}
	e.LastAttack = time.Time{}
	if e.X == e.HomeX && e.Y == e.HomeY {
		e.Path = nil
		e.PathIdx = 0
		e.AI = aiIdle
		return
	}
	if w.terrain == nil {
		return
	}
	path, ok := w.terrain.FindPath(e.X, e.Y, e.HomeX, e.HomeY)
	if !ok || len(path) < 2 {
		w.relocate(e, e.HomeX, e.HomeY)
		e.AI = aiIdle
		e.Path = nil
		return
	}
	w.setMovePath(e, path)
}

// chaseStep walks one greedy tile toward the target. A blocked step uses A*
// and follows a short prefix of that path. The target's own tile is not
// entered; stopping at Chebyshev distance 1 is enough to attack.
func (w *World) chaseStep(e, target *Entity) {
	if e == nil || target == nil || e.Speed <= 0 {
		return
	}
	if e.PathIdx < len(e.Path) {
		return
	}
	if step, ok := w.greedyStep(Point{X: e.X, Y: e.Y}, Point{X: target.X, Y: target.Y}); ok {
		w.setMovePath(e, []Point{{X: e.X, Y: e.Y}, step})
		return
	}
	if w.terrain == nil {
		return
	}
	path, ok := w.terrain.FindPath(e.X, e.Y, target.X, target.Y)
	if !ok || len(path) < 2 {
		return
	}
	// Drop the goal tile so the monster stops next to the player.
	if len(path) >= 2 {
		path = path[:len(path)-1]
	}
	if len(path) < 2 {
		return
	}
	if len(path) > 8 {
		path = path[:8]
	}
	w.setMovePath(e, path)
}

func (w *World) greedyStep(from, to Point) (Point, bool) {
	bestD := chebyshevXY(from.X, from.Y, to.X, to.Y)
	found := false
	var best Point
	for _, d := range stepDirs {
		nx, ny := from.X+d[0], from.Y+d[1]
		if !w.canStep(from.X, from.Y, nx, ny) {
			continue
		}
		nd := chebyshevXY(nx, ny, to.X, to.Y)
		if nd < bestD {
			bestD = nd
			best = Point{X: nx, Y: ny}
			found = true
		}
	}
	return best, found
}

func (w *World) canStep(x, y, nx, ny int) bool {
	if w == nil || w.terrain == nil || !w.IsWalkable(nx, ny) {
		return false
	}
	if w.inSafeZone(nx, ny) && !w.inSafeZone(x, y) {
		return false
	}
	dx, dy := nx-x, ny-y
	if abs(dx) > 1 || abs(dy) > 1 || (dx == 0 && dy == 0) {
		return false
	}
	if dx != 0 && dy != 0 {
		if !w.IsWalkable(x+dx, y) || !w.IsWalkable(x, y+dy) {
			return false
		}
	}
	return true
}

var stepDirs = [8][2]int{
	{1, 0}, {-1, 0}, {0, 1}, {0, -1},
	{1, 1}, {1, -1}, {-1, 1}, {-1, -1},
}

func (w *World) setMovePath(e *Entity, path []Point) {
	if e == nil || len(path) < 2 {
		return
	}
	cp := make([]Point, len(path))
	copy(cp, path)
	e.Path = cp
	e.PathIdx = 0
	e.frac = 0
	if e.Speed <= 0 {
		return
	}
	payload := proto.EntityMove{EntityID: e.ID, Path: toProtoPath(cp), Speed: e.Speed}
	for _, id := range w.grid.Neighbors9(e.X, e.Y) {
		w.sendID(id, proto.CmdS2CEntityMove, 0, payload)
	}
}

func (w *World) relocate(e *Entity, x, y int) {
	if e == nil {
		return
	}
	before := append([]int64(nil), w.grid.Neighbors9(e.X, e.Y)...)
	w.grid.Remove(e.ID)
	e.X, e.Y = x, y
	w.grid.Add(e.ID, x, y)
	after := w.grid.Neighbors9(x, y)
	beforeSet := map[int64]struct{}{}
	for _, id := range before {
		beforeSet[id] = struct{}{}
	}
	afterSet := map[int64]struct{}{}
	for _, id := range after {
		afterSet[id] = struct{}{}
	}
	var entered, left []int64
	for _, id := range after {
		if id == e.ID {
			continue
		}
		if _, ok := beforeSet[id]; !ok {
			entered = append(entered, id)
		}
	}
	for _, id := range before {
		if id == e.ID {
			continue
		}
		if _, ok := afterSet[id]; !ok {
			left = append(left, id)
		}
	}
	w.emitVisibility(e, entered, left)
}

func (w *World) monsterSwing(e, target *Entity, now time.Time) {
	if e == nil || target == nil {
		return
	}
	if w.inSafeZone(target.X, target.Y) {
		w.startReturn(e)
		return
	}
	if !w.rollHit(e, target) {
		w.broadcastDamage(e, target, 0, 0, false, false, true)
		return
	}
	crit := w.rollCrit(nil)
	var amount int
	if crit {
		var tpl MonsterTpl
		if w != nil && w.content != nil {
			tpl = w.towerStats(w.content.Monsters[e.TplID])
		}
		if tpl.DamageMin > 0 || tpl.DamageMax > 0 {
			hi := tpl.DamageMax
			if hi < tpl.DamageMin {
				hi = tpl.DamageMin
			}
			amount = hi - target.Def
			if amount < 1 {
				amount = 1
			}
		} else {
			amount = critLegacyAmount(e.Atk, 1, target.Def)
		}
	} else {
		amount = monsterStrikeDamage(w, e, target)
	}
	if e.bossOwner != 0 {
		amount = max(1, e.Atk-target.Def)
		crit = false
	}
	w.applyDamage(e, target, 0, amount, now, false, crit)
}

func monsterFights(tpl MonsterTpl) bool {
	return tpl.AggroRange > 0 && (tpl.Atk > 0 || tpl.DamageMin > 0 || tpl.DamageMax > 0)
}

func monsterStrikeDamage(w *World, e, target *Entity) int {
	if e == nil || target == nil {
		return 1
	}
	var tpl MonsterTpl
	if w != nil && w.content != nil {
		tpl = w.towerStats(w.content.Monsters[e.TplID])
	}
	if tpl.DamageMin > 0 || tpl.DamageMax > 0 {
		lo, hi := tpl.DamageMin, tpl.DamageMax
		if hi < lo {
			hi = lo
		}
		rolled := lo
		if hi > lo {
			rolled += rand.Intn(hi - lo + 1)
		}
		dmg := rolled - target.Def
		if dmg < 1 {
			dmg = 1
		}
		return dmg
	}
	return computeDamage(e.Atk, 1, target.Def, nil)
}
