package game

import (
	"mirserver/internal/proto"
	"time"
)

// Index is a permanent bit in CaveClears and offsets each region's weather.
type caveSite struct {
	index     uint
	name      string
	x, y, mob int
}

var caveSites = map[string]caveSite{
	"lorencia":      {0, "余烬矿洞", 25, 74, 1},
	"noria":         {1, "月藤石窟", 58, 20, 9},
	"devias":        {2, "霜牙裂隙", 20, 59, 14},
	"dungeon":       {3, "埋骨暗室", 36, 54, 19},
	"raklion":       {4, "冰髓深穴", 59, 48, 33},
	"atlans":        {5, "沉船海窟", 16, 47, 45},
	"calmness":      {6, "镜水暗河", 36, 54, 41},
	"elbeland":      {7, "幻花洞庭", 20, 24, 51},
	"darkforest":    {8, "枯根深窟", 59, 48, 61},
	"loren":         {9, "断旗密道", 20, 59, 104},
	"crywolf":       {10, "狼魂地穴", 58, 20, 68},
	"kanturu":       {11, "齿轮暗井", 36, 54, 79},
	"kalima":        {12, "潮汐祭穴", 59, 48, 88},
	"karutan":       {13, "毒晶岩洞", 20, 59, 96},
	"tarkan":        {14, "流沙墓室", 53, 38, 53},
	"kanturu_ruins": {15, "炉心地窖", 16, 24, 111},
	"icarus":        {16, "浮空岩窟", 54, 53, 57},
}

type forecast struct {
	name            string
	physical, magic int
}

var skies = [...]forecast{{"烈日", 20, 0}, {"雷雨", 0, 20}, {"飞雪", 10, 10}}

const skySeconds = 300

func (s caveSite) sky(now time.Time) forecast {
	return skies[(now.Unix()/skySeconds+int64(s.index))%int64(len(skies))]
}
func (w *World) field() (caveSite, bool) {
	s, ok := caveSites[w.mapID]
	return s, ok && w.realm != nil && !w.instance
}
func (w *World) weatherStrike(a, b *Entity, magic bool, amount int, now time.Time) int {
	if a.Kind != "player" || b.Kind != "monster" {
		return amount
	}
	s, ok := w.field()
	if !ok {
		return amount
	}
	sky := s.sky(now)
	bonus := sky.physical
	if magic {
		bonus = sky.magic
	}
	return amount + amount*bonus/100
}
func (s caveSite) cleared(e *Entity, now time.Time) bool {
	return e.ach.CaveDay == dailyDate(now) && e.ach.CaveClears&(1<<s.index) != 0
}

type caveRun struct {
	site   caveSite
	end    time.Time
	guards map[int64]bool
	paid   bool
}

func (w *World) fieldInfo(e *Entity, now time.Time) map[string]any {
	data := map[string]any{"map": w.mapID}
	if r := w.cave; r != nil {
		data["cave"], data["guards"], data["paid"] = r.site.name, len(r.guards), r.paid
		data["seconds"] = max(0, int(r.end.Sub(now).Seconds()))
	} else if s, ok := w.field(); ok {
		sky := s.sky(now)
		data["site"], data["x"], data["y"], data["done"] = s.name, s.x, s.y, s.cleared(e, now)
		data["monster"] = w.content.Monsters[s.mob].Name
		data["weather"], data["physical"], data["magic"] = sky.name, sky.physical, sky.magic
		data["seconds"] = skySeconds - now.Unix()%skySeconds
		data["exactGold"] = w.content.Treasure.Gold / 2
	}
	return data
}
func (w *World) sendField(e *Entity, now time.Time, msg string) {
	w.send(e, proto.CmdS2CTreasure, 0, map[string]any{"field": w.fieldInfo(e, now), "notice": msg})
}
func (w *World) enterCave(e *Entity, now time.Time) string {
	s, ok := w.field()
	if !ok || e.Dead || petrified(e, now) || w.trades[e.ID] != nil {
		return "当前无法探洞"
	}
	if s.cleared(e, now) {
		return "今日已领取此洞宝藏"
	}
	if chebyshevXY(e.X, e.Y, s.x, s.y) > 1 || !w.IsWalkable(s.x, s.y) {
		return "请到洞口一格内"
	}
	if !w.realm.npcUpdateMu.TryLock() {
		return "洞穴繁忙，请重试"
	}
	arena, err := w.realm.createInstanceLocked(kindDevilSquare, func(a *World) {
		a.cave = &caveRun{site: s, guards: make(map[int64]bool)}
		a.OnTick = caveTick
	})
	w.realm.npcUpdateMu.Unlock()
	if err != nil {
		return "洞穴未开放"
	}
	if !w.transfer(e, arena, 20, 7) {
		w.realm.DestroyInstance(arena)
	}
	return ""
}
func (w *World) startCave(e *Entity, now time.Time) {
	r := w.cave
	r.end = now.Add(120 * time.Second)
	for _, x := range []int{18, 20, 22} {
		m := w.spawnNamedMonster(r.site.mob, x, 10, -1, 2, "守藏者 · "+w.content.Monsters[r.site.mob].Name)
		if m == nil {
			r.end = now
			break
		}
		m.TargetID = e.ID
		r.guards[m.ID] = true
	}
	w.sendField(e, now, "")
}
func caveTick(w *World, now time.Time) {
	for _, id := range w.bySession {
		e := w.entities[id]
		if e.Dead || !now.Before(w.cave.end) {
			w.returnHome(e)
		}
		return
	}
}
func (w *World) caveKill(m, e *Entity, now time.Time) {
	r := w.cave
	if r == nil || !r.guards[m.ID] || e == nil || e.Kind != "player" || e.Dead || !now.Before(r.end) {
		return
	}
	delete(r.guards, m.ID)
	w.sendField(e, now, "")
}

// Explicit collection lets a player make room and retry without losing the clear.
func (w *World) claimCave(e *Entity, now time.Time) string {
	r := w.cave
	if r == nil || r.paid || e.Dead || !now.Before(r.end) || len(r.guards) > 0 || r.site.cleared(e, now) || w.trades[e.ID] != nil {
		return "当前无法领取"
	}
	next := *e
	if !w.addItem(&next, Item{TplID: tplTreasure, Count: 1}) {
		return msgBagFull
	}
	if day := dailyDate(now); next.ach.CaveDay != day {
		next.ach.CaveDay, next.ach.CaveClears = day, 0
	}
	next.ach.CaveClears |= 1 << r.site.index
	if w.persistBag(&next) != nil {
		return "保存失败，请重试"
	}
	*e = next
	r.paid = true
	r.end = now.Add(5 * time.Second)
	w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	return "获得藏宝图 ×1 · 回城后在背包使用"
}
