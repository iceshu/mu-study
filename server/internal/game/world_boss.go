package game

import (
	"fmt"
	"maps"
	"sort"
	"sync"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

// WorldBossDef is one row of configs/events.yaml worldBosses:.
// Spawn times use the same origin clock as EventDef: first at OffsetSec after
// server start, then every EverySec. AnnounceSec seconds before each spawn
// the realm broadcasts a warning.
type WorldBossDef struct {
	ID          string            `yaml:"id"`
	Name        string            `yaml:"name"`
	MonsterTpl  int               `yaml:"monsterTpl"`
	Map         string            `yaml:"map"`
	X           int               `yaml:"x"`
	Y           int               `yaml:"y"`
	EverySec    int               `yaml:"everySec"`
	OffsetSec   int               `yaml:"offsetSec"`
	AnnounceSec int               `yaml:"announceSec"`
	Rewards     []WorldBossReward `yaml:"rewards"`
}

// WorldBossReward is granted to the ranked damage dealer after the kill.
type WorldBossReward struct {
	Rank  int   `yaml:"rank"`
	Items []int `yaml:"items"`
	Gold  int   `yaml:"gold"`
	Exp   int   `yaml:"exp"`
}

// LoadWorldBosses reads worldBosses from configs/events.yaml.
func LoadWorldBosses(path string) ([]WorldBossDef, error) {
	var f struct {
		WorldBosses []WorldBossDef `yaml:"worldBosses"`
	}
	if err := readYAML(path, &f); err != nil {
		return nil, err
	}
	seen := map[string]bool{}
	for i := range f.WorldBosses {
		d := &f.WorldBosses[i]
		switch {
		case d.ID == "" || d.Name == "" || d.Map == "" || seen[d.ID]:
			return nil, fmt.Errorf("world boss %q is incomplete or duplicate", d.ID)
		case d.MonsterTpl <= 0 || d.EverySec <= 0 || d.OffsetSec < 0 || d.AnnounceSec < 0:
			return nil, fmt.Errorf("world boss %s has bad schedule or monster", d.ID)
		case d.AnnounceSec >= d.EverySec:
			return nil, fmt.Errorf("world boss %s announceSec must be < everySec", d.ID)
		}
		ranks := map[int]bool{}
		for _, rw := range d.Rewards {
			if rw.Rank < 1 || ranks[rw.Rank] || rw.Gold < 0 || rw.Exp < 0 {
				return nil, fmt.Errorf("world boss %s has a bad reward", d.ID)
			}
			for _, tpl := range rw.Items {
				if tpl <= 0 {
					return nil, fmt.Errorf("world boss %s reward item invalid", d.ID)
				}
			}
			ranks[rw.Rank] = true
		}
		seen[d.ID] = true
	}
	return f.WorldBosses, nil
}

func (d WorldBossDef) cycleSpawn(origin, now time.Time) time.Time {
	first := origin.Add(secs(d.OffsetSec))
	if now.Before(first) {
		return first
	}
	k := now.Sub(first) / secs(d.EverySec)
	return first.Add(k * secs(d.EverySec))
}

type worldBossRun struct {
	def       WorldBossDef
	cycle     time.Time
	mobID     int64
	damage    map[int64]int
	announced bool
	spawned   bool
	settled   bool
}

type worldBossManager struct {
	r        *Realm
	defs     []WorldBossDef
	origin   time.Time
	stop     chan struct{}
	stopOnce sync.Once
	done     chan struct{}

	mu   sync.Mutex
	runs map[string]*worldBossRun
}

func newWorldBossManager(r *Realm, defs []WorldBossDef, origin time.Time) *worldBossManager {
	for _, d := range defs {
		r.recordBoss(d.scheduleRow(origin.Add(secs(d.OffsetSec))), true)
	}
	return &worldBossManager{
		r: r, defs: defs, origin: origin, runs: map[string]*worldBossRun{},
		stop: make(chan struct{}), done: make(chan struct{}),
	}
}

func (m *worldBossManager) loop() {
	defer close(m.done)
	t := time.NewTicker(time.Second)
	defer t.Stop()
	for {
		select {
		case <-m.stop:
			return
		case now := <-t.C:
			m.tick(now)
		}
	}
}

func (m *worldBossManager) tick(now time.Time) {
	for _, d := range m.defs {
		cycle := d.cycleSpawn(m.origin, now)
		m.mu.Lock()
		run := m.runs[d.ID]
		if run == nil || !run.cycle.Equal(cycle) {
			// Preserve the previous entity for spawn to retire at rollover.
			prev := run
			run = &worldBossRun{def: d, cycle: cycle, damage: map[int64]int{}}
			if prev != nil {
				run.mobID = prev.mobID
			}
			m.runs[d.ID] = run
		}
		announceAt := cycle.Add(-secs(d.AnnounceSec))
		needAnnounce := !run.announced && !now.Before(announceAt) && now.Before(cycle)
		needSpawn := !run.spawned && !now.Before(cycle)
		m.mu.Unlock()

		if needAnnounce {
			m.r.Announce(fmt.Sprintf("「%s」将在 %d 秒后降临！", d.Name, d.AnnounceSec), "event")
			m.mu.Lock()
			if r := m.runs[d.ID]; r != nil && r.cycle.Equal(cycle) {
				r.announced = true
			}
			m.mu.Unlock()
		}
		if needSpawn {
			m.spawn(d, cycle)
		}
	}
}

func (m *worldBossManager) spawn(d WorldBossDef, cycle time.Time) {
	w := m.r.World(d.Map)
	if w == nil {
		m.r.log.Error("world boss map missing", "boss", d.ID, "map", d.Map)
		return
	}
	done := make(chan struct{})
	w.post(func(w *World) {
		defer close(done)
		m.mu.Lock()
		prev := m.runs[d.ID]
		oldID := int64(0)
		if prev != nil {
			oldID = prev.mobID
		}
		m.mu.Unlock()
		if oldID != 0 {
			if old := w.entities[oldID]; old != nil && !old.Dead {
				w.despawnMonsterQuiet(old)
			}
		}
		mob := w.spawnMonster(d.MonsterTpl, d.X, d.Y, -1, 3)
		if mob == nil {
			m.r.log.Error("world boss spawn failed", "boss", d.ID, "tpl", d.MonsterTpl)
			return
		}
		m.mu.Lock()
		run := m.runs[d.ID]
		if run == nil || !run.cycle.Equal(cycle) {
			run = &worldBossRun{def: d, cycle: cycle, damage: map[int64]int{}}
			m.runs[d.ID] = run
		}
		run.mobID = mob.ID
		run.spawned = true
		run.announced = true
		run.settled = false
		run.damage = map[int64]int{}
		m.mu.Unlock()
		m.r.recordBoss(d.scheduleRow(time.Time{}), false)
	})
	<-done
}

func (m *worldBossManager) noteDamage(attacker, target *Entity, amount int) {
	if m == nil || attacker == nil || target == nil || amount <= 0 {
		return
	}
	if attacker.Kind != "player" || target.Kind != "monster" {
		return
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	for _, run := range m.runs {
		if run.spawned && !run.settled && run.mobID == target.ID {
			run.damage[attacker.ID] += amount
			return
		}
	}
}

func (m *worldBossManager) onKill(w *World, mob, killer *Entity) {
	if m == nil || w == nil || mob == nil {
		return
	}
	m.mu.Lock()
	var run *worldBossRun
	for _, r := range m.runs {
		if r.spawned && !r.settled && r.mobID == mob.ID {
			run = r
			break
		}
	}
	if run == nil {
		m.mu.Unlock()
		return
	}
	run.settled = true
	dmg := maps.Clone(run.damage)
	def := run.def
	next := run.cycle.Add(secs(def.EverySec))
	m.mu.Unlock()
	m.r.recordBoss(def.scheduleRow(next), false)

	type entry struct {
		id  int64
		dmg int
	}
	ranked := make([]entry, 0, len(dmg))
	for id, v := range dmg {
		if v > 0 {
			ranked = append(ranked, entry{id: id, dmg: v})
		}
	}
	sort.SliceStable(ranked, func(i, j int) bool {
		if ranked[i].dmg != ranked[j].dmg {
			return ranked[i].dmg > ranked[j].dmg
		}
		return ranked[i].id < ranked[j].id
	})

	rewardOf := map[int]WorldBossReward{}
	for _, rw := range def.Rewards {
		rewardOf[rw.Rank] = rw
	}
	killerName := "勇士们"
	if killer != nil {
		killerName = "「" + killer.Name + "」"
	}
	w.announce(fmt.Sprintf("%s击败了「%s」！伤害排名前三已发放奖励。", killerName, def.Name), "event")

	for i, e := range ranked {
		rank := i + 1
		rw, ok := rewardOf[rank]
		if !ok {
			continue
		}
		hero := w.entities[e.id]
		if hero == nil || hero.Kind != "player" {
			continue
		}
		w.grantWorldBossReward(hero, def.Name, rank, rw)
	}
}

func (w *World) grantWorldBossReward(e *Entity, bossName string, rank int, rw WorldBossReward) {
	if e == nil {
		return
	}
	e.Gold += rw.Gold
	e.ach.Earned += rw.Gold
	if rw.Exp > 0 {
		w.grantExp(e, rw.Exp)
	}
	title := fmt.Sprintf("「%s」第 %d 名奖励", bossName, rank)
	body := "世界 Boss 伤害排名奖励。背包满时附件保留在邮件中。"
	for _, tpl := range rw.Items {
		w.giveItemOrMail(e, Item{TplID: tpl, Count: 1}, title, body)
	}
	if len(rw.Items) == 0 && (rw.Gold > 0 || rw.Exp > 0) {
		w.sendSystemMail(e, title, body, []store.MailAttachment{})
	}
	w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
}

// despawnMonsterQuiet removes a monster without drops or OnKill (cycle replace).
func (w *World) despawnMonsterQuiet(e *Entity) {
	if e == nil || e.Kind != "monster" {
		return
	}
	w.endBossCast(e)
	e.Dead = true
	neighbors := w.grid.Neighbors9(e.X, e.Y)
	w.grid.Remove(e.ID)
	delete(w.entities, e.ID)
	gone := proto.AOIDespawn{IDs: []int64{e.ID}}
	for _, id := range neighbors {
		if id == e.ID {
			continue
		}
		w.sendID(id, proto.CmdS2CAOIDespawn, 0, gone)
	}
}
