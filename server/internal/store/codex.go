package store

import "maps"

type CodexKill struct {
	Count int   `json:"count"`
	First int64 `json:"first,omitempty"`
}

type Codex struct {
	Stars    map[int]int       `json:"stars,omitempty"`
	Monsters map[int]CodexKill `json:"monsters,omitempty"`
	Items    map[int]bool      `json:"items,omitempty"`
	Maps     map[string]bool   `json:"maps,omitempty"`
	Rewards  uint64            `json:"rewards,omitempty"`
	Pages    int               `json:"pages,omitempty"`
}

// Items and Maps are copy-on-write on discovery. Kill counts change in place.
func (c Codex) Snapshot() Codex {
	c.Monsters = maps.Clone(c.Monsters)
	c.Stars = maps.Clone(c.Stars)
	return c
}
