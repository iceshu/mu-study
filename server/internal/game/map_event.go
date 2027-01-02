package game

import (
	"fmt"
	"os"
	"path/filepath"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type eventSite struct{ X, Y, Surge int }
type mapEventDef struct {
	Kind                                     string
	Interval, Count, Pile, Tpl, Goal, Reward int
}
type mapEventConfig struct {
	Offset, Every, Duration int
	Sites                   map[string]eventSite
	Rotation                []mapEventDef
}

func (c *Content) loadMapEvents(dir string) error {
	path := filepath.Join(dir, "map_events.yaml")
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	d := &c.MapEvents
	if err := readYAML(path, d); err != nil {
		return err
	}
	if d.Offset < 0 || d.Offset > 86400 || d.Duration < 1 || d.Duration >= d.Every || d.Every > 86400 || len(d.Sites) == 0 || len(d.Rotation) == 0 {
		return fmt.Errorf("map_events.yaml: invalid schedule")
	}
	for name, s := range d.Sites {
		m := c.Monsters[s.Surge]
		if name == "" || s.X < 0 || s.Y < 0 || m.HP <= 0 || m.Boss || m.Static || m.Event {
			return fmt.Errorf("map_events.yaml: invalid site %s", name)
		}
	}
	for _, v := range d.Rotation {
		valid := false
		switch v.Kind {
		case "rain", "surge":
			valid = v.Interval > 0 && v.Interval <= d.Duration && v.Count > 0 && v.Count <= 30 && ((d.Duration-1)/v.Interval+1)*v.Count <= 300
			if v.Kind == "rain" {
				valid = valid && v.Pile > 0 && v.Pile <= 10000
			}
		case "goblin":
			valid = c.Monsters[v.Tpl].ID == "golden_goblin" && v.Interval == 0
		}
		if !valid || v.Goal < 1 || v.Reward < 1 || v.Reward > 1000000 {
			return fmt.Errorf("map_events.yaml: invalid rotation entry %q", v.Kind)
		}
	}
	return nil
}

// All mutations run on the map loop. Only IDs minted by this opening count,
// never ambient monsters, the timed hunt or ordinary gold drops.
type mapEventRun struct {
	mapEventDef
	end, nextPush time.Time
	pulse         int
	targets       map[int64]bool
	scores        map[int64]int
}

func (w *World) tickMapEvent(now time.Time) {
	if w.instance || w.content == nil {
		return
	}
	d := w.content.MapEvents
	site, ok := d.Sites[w.mapID]
	if !ok {
		return
	}
	if w.eventStart.IsZero() {
		w.eventStart = now.Add(secs(d.Offset))
	}
	if now.Before(w.eventStart) {
		return
	}
	if r := w.mapEvent; r != nil && !now.Before(r.end) {
		w.finishMapEvent()
	}
	slot := int(now.Sub(w.eventStart) / secs(d.Every))
	start := w.eventStart.Add(secs(slot * d.Every))
	end := start.Add(secs(d.Duration))
	if !now.Before(end) {
		return
	}
	r := w.mapEvent
	if r == nil {
		r = &mapEventRun{mapEventDef: d.Rotation[slot%len(d.Rotation)], end: end, pulse: -1, targets: map[int64]bool{}, scores: map[int64]int{}}
		w.mapEvent = r
	}
	pulse := 0
	if r.Interval > 0 {
		pulse = int(now.Sub(start) / secs(r.Interval))
	}
	if pulse > r.pulse {
		r.pulse = pulse
		r.spawn(w, site, now)
	}
	if now.Before(r.nextPush) {
		return
	}
	r.nextPush = now.Add(time.Second)
	x, y, left := site.X, site.Y, 0
	var piles []proto.DropInfo
	for id := range r.targets {
		if mob := w.entities[id]; mob != nil {
			left++
			if r.Kind == "goblin" {
				x, y = mob.X, mob.Y
			}
		} else if drop := w.drops[id]; drop != nil {
			left++
			piles = append(piles, proto.DropInfo{ID: id, X: drop.X, Y: drop.Y, Count: drop.Count})
		} else {
			delete(r.targets, id)
		}
	}
	for _, id := range w.bySession {
		if e := w.entities[id]; e != nil {
			state := map[string]any{
				"active": true, "mapId": w.mapID, "kind": r.Kind, "x": x, "y": y, "left": left,
				"seconds": int((end.Sub(now) + time.Second - 1) / time.Second),
				"mine":    r.scores[e.AccountID], "goal": r.Goal, "reward": r.Reward,
			}
			// Include current piles for late arrivals, not just players present at spawn.
			if len(piles) > 0 {
				state["piles"] = piles
			}
			w.send(e, proto.CmdS2CMapEvent, 0, state)
		}
	}
}

func (r *mapEventRun) spawn(w *World, s eventSite, now time.Time) {
	count, tpl, name := r.Count, s.Surge, "狂潮·"+w.content.Monsters[s.Surge].Name
	if r.Kind == "goblin" {
		count, tpl, name = 1, r.Tpl, "宝藏哥布林"
	}
	for i := 0; i < count; i++ {
		x, y, ok := w.randomWalkable(s.X, s.Y, 4)
		if !ok {
			return
		}
		if r.Kind == "rain" {
			drop := w.spawnDrop(x, y, Item{Count: r.Pile}, now)
			r.targets[drop.ID] = true
		} else if mob := w.spawnNamedMonster(tpl, x, y, -1, 4, name); mob != nil {
			r.targets[mob.ID] = true
		}
	}
}

func (r *mapEventRun) credit(e *Entity, id int64, n int, now time.Time) {
	if r == nil || !r.targets[id] || e == nil || e.Kind != "player" || e.AccountID <= 0 || n <= 0 || !now.Before(r.end) {
		return
	}
	if r.Kind == "rain" {
		delete(r.targets, id)
	}
	r.scores[e.AccountID] += n
}

func (w *World) finishMapEvent() {
	r := w.mapEvent
	w.mapEvent = nil
	for id := range r.targets {
		if drop := w.drops[id]; drop != nil {
			delete(w.drops, id)
			w.broadcastAt(drop.X, drop.Y, proto.CmdS2CDropDespawn, proto.DropDespawn{IDs: []int64{id}})
		} else {
			w.despawnMonsterQuiet(w.entities[id])
		}
	}
	w.sendAll(proto.CmdS2CMapEvent, map[string]any{"active": false, "mapId": w.mapID})
	online := make(map[int64]*Entity)
	for _, id := range w.bySession {
		if e := w.entities[id]; e != nil {
			online[e.AccountID] = e
		}
	}
	for account, n := range r.scores {
		if n >= r.Goal {
			hero := online[account]
			if hero == nil {
				hero = &Entity{AccountID: account}
			}
			w.sendSystemMail(hero, "地图事件 · 参与奖励", fmt.Sprintf("本次贡献 %d，已达成目标 %d。", n, r.Goal), []store.MailAttachment{{Gold: r.Reward}})
		}
	}
}
