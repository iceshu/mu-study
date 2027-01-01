package game

import (
	"fmt"
	"maps"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"time"

	"mirserver/internal/conf"
	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

const codexTitle = 53

type codexReward struct {
	ID    int    `json:"id"`
	Goal  int    `json:"goal"`
	Gold  int    `json:"gold"`
	Gems  int    `json:"gems"`
	Title string `json:"title"`
	Done  bool   `yaml:"-" json:"done"`
}
type CodexConfig struct {
	gear    gearCodexConfig
	album   cardAlbumConfig
	Size    int           `yaml:"page_size"`
	Defense int           `yaml:"defense_per_page"`
	Cap     int           `yaml:"defense_cap"`
	Rewards []codexReward `yaml:"milestones"`
	entries [4][]codexEntry
}
type codexEntry struct {
	ID     int    `json:"id,omitempty"`
	Map    string `json:"map,omitempty"`
	Name   string `json:"name"`
	Source string `json:"source,omitempty"`
	Count  int    `json:"count"`
	First  int64  `json:"first,omitempty"`
}

func (c *Content) loadCodex(dir string) error {
	path := filepath.Join(dir, "codex.yaml")
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	cfg := &c.Codex
	if err := readYAML(path, cfg); err != nil {
		return err
	}
	// The compact client displays eight entries and up to five milestones.
	if cfg.Size != 8 || cfg.Defense < 0 || cfg.Defense > 5 || cfg.Cap < 0 || cfg.Cap > 50 || len(cfg.Rewards) == 0 || len(cfg.Rewards) > 5 {
		return fmt.Errorf("codex.yaml: invalid pages or rewards")
	}
	if err := cfg.gear.load(dir); err != nil {
		return err
	}
	if err := c.loadCardAlbum(dir); err != nil {
		return err
	}
	var world struct {
		Maps []conf.MapDef `yaml:"maps"`
	}
	if err := readYAML(filepath.Join(dir, "server.yaml"), &world); err != nil {
		return err
	}
	mapNames := make(map[string]string, len(world.Maps))
	for _, m := range world.Maps {
		mapNames[m.ID] = m.Name
	}
	monsterSources := make(map[int][]string)
	for _, s := range c.Spawns {
		if name := mapNames[s.Map]; name != "" && !slices.Contains(monsterSources[s.TplID], name) {
			monsterSources[s.TplID] = append(monsterSources[s.TplID], name)
		}
	}
	for _, m := range sortedValues(c.Monsters) {
		if !m.Static {
			source := "野外狩猎"
			if names := monsterSources[m.TplID]; len(names) > 0 {
				source = "出没：" + joinSources(names)
			}
			cfg.entries[0] = append(cfg.entries[0], codexEntry{ID: m.TplID, Name: m.Name, Source: source})
		}
	}
	itemSources := make(map[int][]string)
	for _, m := range sortedValues(c.Monsters) {
		for _, d := range m.Drops {
			if _, ok := c.Items[d.TplID]; ok && !slices.Contains(itemSources[d.TplID], m.Name) {
				itemSources[d.TplID] = append(itemSources[d.TplID], m.Name)
			}
		}
	}
	for _, shop := range sortedValues(c.Shops) {
		for _, offer := range shop.Items {
			if !slices.Contains(itemSources[offer.TplID], "商店") {
				itemSources[offer.TplID] = append(itemSources[offer.TplID], "商店")
			}
		}
	}
	for _, it := range sortedValues(c.Items) {
		source := "游戏探索"
		if names := itemSources[it.TplID]; len(names) > 0 {
			source = "来源：" + joinSources(names)
		}
		cfg.entries[1] = append(cfg.entries[1], codexEntry{ID: it.TplID, Name: it.Name, Source: source})
	}
	for _, m := range world.Maps {
		cfg.entries[2] = append(cfg.entries[2], codexEntry{Map: m.ID, Name: m.Name, Source: "到达该地图后收录"})
	}
	for _, a := range c.Achievements {
		if a.ID == codexTitle {
			return fmt.Errorf("reserved codex title id %d", codexTitle)
		}
		if a.Title != "" {
			cfg.entries[3] = append(cfg.entries[3], codexEntry{ID: a.ID, Name: a.Title})
		}
	}
	available := 0
	for _, tab := range cfg.entries {
		available += len(tab)
	}
	var used uint64
	goal := 0
	hasTitle := false
	for _, r := range cfg.Rewards {
		if r.ID < 1 || r.ID > 64 || used&r.bit() != 0 || r.Goal <= goal || r.Goal > available || r.Gold < 0 || r.Gold > 10000000 || r.Gems < 0 || r.Gems > 10 || r.Gems > 0 && c.Items[tplBless].Name == "" || r.Title != "" && hasTitle {
			return fmt.Errorf("codex.yaml: invalid milestone %d", r.ID)
		}
		used |= r.bit()
		goal = r.Goal
		if r.Title != "" {
			hasTitle = true
			c.Achievements = append(c.Achievements, Achievement{ID: codexTitle, Group: "足迹", Metric: "codex", Goal: r.Goal, Title: r.Title, Name: "图鉴收藏"})
			cfg.entries[3] = append(cfg.entries[3], codexEntry{ID: codexTitle, Name: r.Title})
			available++
		}
	}
	return nil
}
func joinSources(names []string) string {
	return strings.Join(names, "、")
}

func (r codexReward) bit() uint64 { return 1 << (r.ID - 1) }

// Entity copies stage bag transactions. Never mutate their shared discovery sets.
func discover[K comparable](seen map[K]bool, id K) map[K]bool {
	if seen == nil {
		seen = make(map[K]bool)
	} else {
		seen = maps.Clone(seen)
	}
	seen[id] = true
	return seen
}
func (e *Entity) collectItem(id int) {
	if id > 0 && !e.codex.Items[id] {
		e.codex.Items = discover(e.codex.Items, id)
		e.dirty = true
	}
}
func (e *Entity) visit(id string) {
	if id != "" && !e.codex.Maps[id] {
		e.codex.Maps = discover(e.codex.Maps, id)
		e.dirty = true
	}
}
func (e *Entity) recordKill(id int, now time.Time) {
	if id <= 0 {
		return
	}
	if e.codex.Monsters == nil {
		e.codex.Monsters = make(map[int]store.CodexKill)
	}
	k := e.codex.Monsters[id]
	if k.Count == 0 {
		k.First = now.Unix()
	}
	k.Count++
	e.codex.Monsters[id] = k
	e.dirty = true
}
func (w *World) backfillCodex(e *Entity) {
	collect := func(it Item) {
		e.collectItem(it.TplID)
		for _, code := range it.Exc {
			e.collectItem(w.gemID(code))
		}
	}
	for _, it := range e.Inv {
		collect(it)
	}
	for _, it := range e.Equip {
		collect(it)
	}
	if e.ach.CastleWon {
		e.visit(kindBloodCastle)
	}
	if e.ach.SquareBest > 0 {
		e.visit(kindDevilSquare)
	}
	// One kill can advance several quests. Use a lower bound, not their sum.
	for _, q := range e.Quests {
		for id, n := range q.Kills {
			if n > e.codex.Monsters[id].Count {
				if e.codex.Monsters == nil {
					e.codex.Monsters = make(map[int]store.CodexKill)
				}
				e.codex.Monsters[id] = store.CodexKill{Count: n}
				e.dirty = true
			}
		}
	}
}
func (w *World) codexDefense(e *Entity) int {
	if w.content == nil {
		return 0
	}
	c := &w.content.Codex
	return min(c.Cap, c.Defense*e.codex.Pages)
}
func (c *CodexConfig) progress(e *Entity, rows *[4][]codexEntry) (total, pages int) {
	for i, tab := range c.entries {
		full := true
		for j, r := range tab {
			switch i {
			case 0:
				k := e.codex.Monsters[r.ID]
				r.Count, r.First = k.Count, k.First
			case 1:
				if e.codex.Items[r.ID] {
					r.Count = 1
				}
			case 2:
				if e.codex.Maps[r.Map] {
					r.Count = 1
				}
			case 3:
				if e.ach.Unlocked&(Achievement{ID: r.ID}).bit() != 0 {
					r.Count = 1
				}
			}
			if r.Count > 0 {
				total++
			} else {
				full = false
			}
			if (j+1)%c.Size == 0 || j+1 == len(tab) {
				if full {
					pages++
				}
				full = true
			}
			if rows != nil {
				rows[i] = append(rows[i], r)
			}
		}
	}
	return
}

// High-water pages retain earned defense when the catalog grows. Commit the
// milestone bits, currency, pending gem ledger and title in one character save.
func (w *World) grantCodex(e *Entity) {
	c := &w.content.Codex
	if c.Size == 0 {
		return
	}
	total, pages := c.progress(e, nil)
	if pages <= e.codex.Pages && !slices.ContainsFunc(c.Rewards, func(r codexReward) bool { return total >= r.Goal && e.codex.Rewards&r.bit() == 0 }) {
		return
	}
	next := *e
	next.codex.Pages = max(e.codex.Pages, pages)
	var titles []int
	for _, r := range c.Rewards {
		if total < r.Goal || next.codex.Rewards&r.bit() != 0 {
			continue
		}
		gold, ok := addGold(next.Gold, r.Gold)
		if !ok {
			return
		}
		next.Gold = gold
		next.ach.PendingGems += r.Gems
		next.codex.Rewards |= r.bit()
		if r.Title != "" {
			next.ach.Unlocked |= Achievement{ID: codexTitle}.bit()
			titles = append(titles, codexTitle)
		}
	}
	w.recompute(&next, false)
	if err := w.persistBag(&next); err != nil {
		w.log.Warn("codex grant", "err", err)
		return
	}
	*e = next
	w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
	w.sendAchievements(e, 0, titles, "")
}
func (w *World) codexState(e *Entity) map[string]any {
	cfg := &w.content.Codex
	var rows [4][]codexEntry
	total, _ := cfg.progress(e, &rows)
	rewards := slices.Clone(cfg.Rewards)
	for i, r := range rewards {
		rewards[i].Done = e.codex.Rewards&r.bit() != 0
	}
	return map[string]any{"album": w.albumState(e), "gear": w.gearCodexState(e), "tabs": rows, "total": total, "size": cfg.Size, "pages": e.codex.Pages, "defense": w.codexDefense(e), "cap": cfg.Cap, "per": cfg.Defense, "rewards": rewards, "pending": e.ach.PendingGems}
}
func (w *World) onCodex(s *net.Session, f proto.Frame) {
	w.post(func(w *World) {
		if e := w.playerOf(s); e != nil && w.content != nil && w.content.Codex.Size > 0 {
			w.send(e, proto.CmdS2CCodex, f.Seq, w.codexState(e))
		}
	})
}
