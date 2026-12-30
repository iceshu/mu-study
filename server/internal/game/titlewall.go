package game

import (
	"errors"
	"fmt"
	"os"
)

type titleTier struct {
	Count   int `json:"count"`
	Defense int `json:"defense"`
}

type titleWall struct {
	Owned   int         `json:"owned"`
	Total   int         `json:"total"`
	Defense int         `json:"defense"`
	Tiers   []titleTier `json:"tiers"`
}

func (c *Content) loadTitleWall(path string) error {
	var tiers []titleTier
	if err := readYAML(path, &tiers); err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return nil
		}
		return err
	}
	var prev titleTier
	for _, t := range tiers {
		if t.Count <= prev.Count || t.Count > 64 || t.Defense <= prev.Defense || t.Defense > 100 {
			return fmt.Errorf("invalid titlewall tier %+v", t)
		}
		prev = t
	}
	c.titleTiers = tiers
	return nil
}

// Only catalogued, wearable achievement IDs count, never temporary nameplate overlays.
func (w *World) titleWall(e *Entity) titleWall {
	var wall titleWall
	if w.content == nil {
		return wall
	}
	wall.Tiers = w.content.titleTiers
	for _, a := range w.content.Achievements {
		if a.Title == "" {
			continue
		}
		wall.Total++
		if e.ach.Unlocked&a.bit() != 0 {
			wall.Owned++
		}
	}
	for _, t := range wall.Tiers {
		if wall.Owned < t.Count {
			break
		}
		wall.Defense = t.Defense
	}
	return wall
}
