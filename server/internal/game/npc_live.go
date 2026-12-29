package game

import (
	"fmt"
	"mirserver/internal/proto"
)

func cloneNPC(n NpcTpl) NpcTpl { n.Dialog = append([]string(nil), n.Dialog...); return n }
func (c *Content) SnapshotNPCs() map[int]NpcTpl {
	c.npcMu.RLock()
	defer c.npcMu.RUnlock()
	out := make(map[int]NpcTpl, len(c.NPCs))
	for id, n := range c.NPCs {
		out[id] = cloneNPC(n)
	}
	return out
}
func (c *Content) LookupNPC(id int) (NpcTpl, bool) {
	c.npcMu.RLock()
	defer c.npcMu.RUnlock()
	n, ok := c.NPCs[id]
	return cloneNPC(n), ok
}
func (c *Content) replaceNPCs(npcs map[int]NpcTpl) {
	c.npcMu.Lock()
	defer c.npcMu.Unlock()
	c.NPCs = npcs
}
func (w *World) addNPC(n NpcTpl) *Entity {
	e := &Entity{ID: w.allocID(), Kind: "npc", TplID: n.ID, Name: n.Name, X: n.X, Y: n.Y, HP: 1, MaxHP: 1, SpawnIdx: -1}
	w.entities[e.ID] = e
	w.grid.Add(e.ID, e.X, e.Y)
	return e
}

// refreshNPCs runs exclusively on the world queue. Old viewers must forget
// even same-cell renames; broadcastSpawn then supplies the full replacement.
func (w *World) refreshNPCs(npcs map[int]NpcTpl) {
	seen := map[int]bool{}
	for id, e := range w.entities {
		if e.Kind != "npc" || e.TplID == escortCart {
			continue
		}
		n, ok := npcs[e.TplID]
		if ok && n.Map == w.mapID && n.X == e.X && n.Y == e.Y && n.Name == e.Name {
			seen[n.ID] = true
			continue
		}
		gone := proto.AOIDespawn{IDs: []int64{id}}
		for _, viewer := range w.grid.Neighbors9(e.X, e.Y) {
			if viewer != id {
				w.sendID(viewer, proto.CmdS2CAOIDespawn, 0, gone)
			}
		}
		w.grid.Remove(id)
		if !ok || n.Map != w.mapID {
			delete(w.entities, id)
			continue
		}
		e.X, e.Y, e.Name = n.X, n.Y, n.Name
		w.grid.Add(id, e.X, e.Y)
		w.broadcastSpawn(e)
		seen[n.ID] = true
	}
	for id, n := range npcs {
		if n.Map == w.mapID && !seen[id] {
			w.broadcastSpawn(w.addNPC(n))
		}
	}
}

// pushNPCs reports queue acknowledgement, not socket delivery. Called while
// npcUpdateMu is held, so an instance cannot fall between snapshot and publish.
func (r *Realm) pushNPCs(npcs map[int]NpcTpl) error {
	// A previous timed-out enqueue may arrive late; always reconcile to the
	// latest committed snapshot, never resurrect an older revision.
	return r.eachWorldSync("committed but push failed", func(w *World) {
		w.refreshNPCs(w.content.SnapshotNPCs())
	})
}

func (r *Realm) validateNPCs(npcs map[int]NpcTpl) error {
	cur := r.currentContent()
	c := &Content{NPCs: map[int]NpcTpl{}, Shops: map[int]ShopTpl{}, Quests: map[int]QuestTpl{}, Classes: cur.Classes, Skills: cur.Skills, Items: cur.Items, Monsters: cur.Monsters}
	ns := make([]NpcTpl, 0, len(npcs))
	for _, n := range npcs {
		terrain, ok := r.terrains[n.Map]
		if !ok {
			return fmt.Errorf("npc %d references unknown map %s", n.ID, n.Map)
		}
		if !terrain.IsWalkable(n.X, n.Y) {
			return fmt.Errorf("npc %d tile %d,%d is not walkable", n.ID, n.X, n.Y)
		}
		ns = append(ns, n)
	}
	shops := make([]ShopTpl, 0, len(cur.Shops))
	for _, s := range cur.Shops {
		shops = append(shops, s)
	}
	quests := make([]QuestTpl, 0, len(cur.Quests))
	for _, q := range cur.Quests {
		quests = append(quests, q)
	}
	if err := fillTown(c, ns, shops, quests); err != nil {
		return err
	}
	return validateCatalog(c)
}
