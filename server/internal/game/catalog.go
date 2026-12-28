package game

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"net/http"
	"slices"
	"sync/atomic"
)

// Catalog is the client-facing subset of Content, served as
// /content/catalog.json. Clients cache it and refetch when Version changes,
// so nothing in it may be duplicated as constants in client code.
type Catalog struct {
	Upgrades []UpgradeRule `json:"upgrades"`
	Sets     []SetRule     `json:"sets"`
	Recipes  []ChaosRecipe `json:"recipes"`
	Version  string        `json:"version"`
	Classes  []ClassTpl    `json:"classes"`
	Skills   []SkillTpl    `json:"skills"`
	Items    []ItemTpl     `json:"items"`
	Shops    []ShopTpl     `json:"shops"`
	Quests   []QuestTpl    `json:"quests"`
	Exp      ExpCurve      `json:"exp"`
	// NpcShops maps a shop NPC id to the shop it opens.
	NpcShops map[int]int `json:"npcShops"`
	// NpcGreetings maps NPC id to offline greeting from npcs.yaml.
	NpcGreetings map[int]string `json:"npcGreetings"`
	// MonsterNames lets quest text name kill targets.
	MonsterNames map[int]string `json:"monsterNames"`
	// MonsterRates exposes documented PvM attack/defense rates (tplId 1-8).
	MonsterRates map[int]MonsterRate `json:"monsterRates,omitempty"`
	// Combat is hit/crit knobs from configs/combat.yaml.
	Combat CombatRules `json:"combat"`
	// NpcLocations lets the client path to quest NPCs without hardcoding tiles.
	NpcLocations map[int]QuestNavPoint `json:"npcLocations"`
	// MonsterSpawns is the first spawn point per monster tpl (quest kill navigation).
	MonsterSpawns map[int]QuestNavPoint `json:"monsterSpawns"`
}

// QuestNavPoint is a map tile used by client quest navigation.
type QuestNavPoint struct {
	Map string `json:"map"`
	X   int    `json:"x"`
	Y   int    `json:"y"`
}

// MonsterRate is the documented OpenMU PvM hit pair for one monster tpl.
type MonsterRate struct {
	AttackRate  int `json:"attackRate"`
	DefenseRate int `json:"defenseRate"`
}

type publishedCatalog struct {
	version string
	body    []byte
}

// catalogStore is embedded by pointer so copies of Content share it.
type catalogStore struct {
	cur atomic.Pointer[publishedCatalog]
}

func sortedValues[K int, V any](m map[K]V) []V {
	keys := make([]K, 0, len(m))
	for k := range m {
		keys = append(keys, k)
	}
	slices.Sort(keys)
	out := make([]V, 0, len(keys))
	for _, k := range keys {
		out = append(out, m[k])
	}
	return out
}

// buildCatalog renders c deterministically; Version hashes the body.
func (c *Content) buildCatalog() (Catalog, []byte, error) {
	cat := Catalog{
		Upgrades:     sortedValues(c.Upgrades),
		Sets:         sortedValues(c.Sets),
		Recipes:      sortedValues(c.Recipes),
		Classes:      sortedValues(c.Classes),
		Skills:       sortedValues(c.Skills),
		Items:        sortedValues(c.Items),
		Shops:        sortedValues(c.Shops),
		Quests:       sortedValues(c.Quests),
		Exp:          c.Exp,
		NpcShops:     map[int]int{},
		NpcGreetings: map[int]string{},
		MonsterNames:  make(map[int]string, len(c.Monsters)),
		MonsterRates:  make(map[int]MonsterRate),
		NpcLocations: make(map[int]QuestNavPoint, len(c.NPCs)),
		MonsterSpawns: make(map[int]QuestNavPoint),
		Combat:        c.combatRules(),
	}
	for id, n := range c.SnapshotNPCs() {
		if n.ShopID > 0 {
			cat.NpcShops[id] = n.ShopID
		}
		if n.Greeting != "" {
			cat.NpcGreetings[id] = n.Greeting
		}
		cat.NpcLocations[id] = QuestNavPoint{Map: n.Map, X: n.X, Y: n.Y}
	}
	for id, m := range c.Monsters {
		cat.MonsterNames[id] = m.Name
		if m.AttackRate > 0 || m.DefenseRate > 0 {
			cat.MonsterRates[id] = MonsterRate{AttackRate: m.AttackRate, DefenseRate: m.DefenseRate}
		}
	}
	// First spawn group per tpl keeps navigation stable (matches prior client tables).
	for _, s := range c.Spawns {
		if _, ok := cat.MonsterSpawns[s.TplID]; ok {
			continue
		}
		cat.MonsterSpawns[s.TplID] = QuestNavPoint{Map: s.Map, X: s.X, Y: s.Y}
	}
	body, err := json.Marshal(cat)
	if err != nil {
		return Catalog{}, nil, fmt.Errorf("catalog: %w", err)
	}
	sum := sha256.Sum256(body)
	cat.Version = hex.EncodeToString(sum[:8])
	body, err = json.Marshal(cat)
	if err != nil {
		return Catalog{}, nil, fmt.Errorf("catalog: %w", err)
	}
	return cat, body, nil
}

// publishCatalog rebuilds the served catalog and Version. Call it after any
// change to classes, skills, items, shops, quests, exp or shop NPCs.
func (c *Content) publishCatalog() error {
	cat, body, err := c.buildCatalog()
	if err != nil {
		return err
	}
	if c.catalog == nil {
		c.catalog = &catalogStore{}
	}
	c.catalog.cur.Store(&publishedCatalog{version: cat.Version, body: body})
	c.Version = cat.Version
	return nil
}

// CatalogVersion is the hash clients compare against their cache.
func (c *Content) CatalogVersion() string {
	if c == nil || c.catalog == nil {
		return ""
	}
	if p := c.catalog.cur.Load(); p != nil {
		return p.version
	}
	return ""
}

// CatalogHandler serves GET /content/catalog.json with an ETag. The body is
// public game data: no auth, but no-cache so clients revalidate.
func (r *Realm) CatalogHandler() http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
		if req.Method != http.MethodGet && req.Method != http.MethodHead {
			w.Header().Set("Allow", "GET, HEAD")
			http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
			return
		}
		c := r.currentContent()
		if c == nil || c.catalog == nil || c.catalog.cur.Load() == nil {
			http.Error(w, "catalog unavailable", http.StatusServiceUnavailable)
			return
		}
		p := c.catalog.cur.Load()
		etag := `"` + p.version + `"`
		w.Header().Set("ETag", etag)
		w.Header().Set("Cache-Control", "no-cache")
		w.Header().Set("Content-Type", "application/json; charset=utf-8")
		if req.Header.Get("If-None-Match") == etag {
			w.WriteHeader(http.StatusNotModified)
			return
		}
		_, _ = w.Write(p.body)
	})
}
