package main

import (
	"fmt"
	"path/filepath"
	"sync"

	"mirserver/internal/conf"
	"mirserver/internal/game"
	gamemap "mirserver/internal/game/map"
)

// assets holds everything the bots need to know about the game. All of it
// comes from the server configuration (server.yaml, skills.yaml, the Tiled
// maps), so a bot never carries a game number of its own.
type assets struct {
	serverDir string
	content   *game.Content
	// attack is the basic attack skill: free, physical, usable by the class.
	attack game.SkillTpl

	mu       sync.Mutex
	mapPaths map[string]string
	maps     map[string]*gamemap.Map
}

// loadAssets reads the server configuration and content tables.
func loadAssets(serverDir string, class int) (*assets, error) {
	cfg, err := conf.Load(filepath.Join(serverDir, "configs", "server.yaml"))
	if err != nil {
		return nil, fmt.Errorf("server config: %w", err)
	}
	content, err := game.LoadContent(filepath.Join(serverDir, "configs"))
	if err != nil {
		return nil, fmt.Errorf("content: %w", err)
	}
	skill, err := pickAttackSkill(content.Skills, class)
	if err != nil {
		return nil, err
	}
	a := &assets{
		serverDir: serverDir,
		content:   content,
		attack:    skill,
		mapPaths:  make(map[string]string, len(cfg.Maps)),
		maps:      map[string]*gamemap.Map{},
	}
	for _, m := range cfg.Maps {
		a.mapPaths[m.ID] = m.Path
	}
	return a, nil
}

// pickAttackSkill returns the basic attack of a class: the cheapest physical
// skill that every class of that kind may use.
func pickAttackSkill(skills map[int]game.SkillTpl, class int) (game.SkillTpl, error) {
	best := game.SkillTpl{}
	found := false
	for _, sk := range skills {
		if sk.Kind != "phys" || sk.MP != 0 {
			continue
		}
		if sk.ReqClass != 0 && sk.ReqClass != class {
			continue
		}
		if !found || sk.ID < best.ID {
			best = sk
			found = true
		}
	}
	if !found {
		return best, fmt.Errorf("no basic attack skill for class %d", class)
	}
	return best, nil
}

// mapFor loads and caches the Tiled map of a map id.
func (a *assets) mapFor(id string) (*gamemap.Map, error) {
	a.mu.Lock()
	defer a.mu.Unlock()
	if m, ok := a.maps[id]; ok {
		return m, nil
	}
	rel, ok := a.mapPaths[id]
	if !ok {
		return nil, fmt.Errorf("unknown map %q", id)
	}
	path := rel
	if !filepath.IsAbs(path) {
		// The map path in server.yaml is relative to the server directory.
		path = filepath.Join(a.serverDir, path)
	}
	m, err := gamemap.Load(path)
	if err != nil {
		return nil, fmt.Errorf("map %s: %w", id, err)
	}
	a.maps[id] = m
	return m, nil
}
