package game

import (
	"cmp"
	"fmt"
	"mirserver/internal/proto"
	"mirserver/internal/store"
	"os"
	"slices"
	"time"
)

type RaceConfig struct {
	Daily  int      `json:"daily"`
	Radius int      `json:"radius"`
	Route  [][2]int `json:"route"`
	Tiers  []struct {
		MS   int `json:"ms"`
		Gold int `json:"gold"`
	} `json:"tiers"`
}

func (c *Content) loadRace(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	r := &c.Race
	if err := readYAML(path, r); err != nil {
		return err
	}
	if r.Daily < 1 || r.Radius < 1 || r.Radius > 5 || len(r.Route) < 3 || len(r.Route) > len(store.RaceRecord{}.Splits) || len(r.Tiers) != 3 {
		return fmt.Errorf("race.yaml: invalid rules")
	}
	for i, p := range r.Route {
		if p[0] < 0 || p[1] < 0 || p[0] >= 100 || p[1] >= 100 || i > 0 && nearGate(p[0], p[1], r.Route[i-1], 2*r.Radius) {
			return fmt.Errorf("race.yaml: invalid gate %d", i)
		}
	}
	for i, t := range r.Tiers {
		if t.MS <= 0 || t.Gold <= 0 || i > 0 && (t.MS <= r.Tiers[i-1].MS || t.Gold >= r.Tiers[i-1].Gold) {
			return fmt.Errorf("race.yaml: invalid tier %d", i)
		}
	}
	return nil
}
func nearGate(x, y int, p [2]int, r int) bool { return (x-p[0])*(x-p[0])+(y-p[1])*(y-p[1]) <= r*r }

type raceRun struct {
	start  time.Time
	next   int
	splits [12]int
}
type raceEntry struct {
	Name string `json:"name"`
	MS   int    `json:"ms"`
}

func raceBoard(players []rankCandidate) []raceEntry {
	rows := []raceEntry{}
	for _, p := range players {
		if p.RaceMS > 0 {
			rows = append(rows, raceEntry{p.Name, p.RaceMS})
		}
	}
	slices.SortFunc(rows, func(a, b raceEntry) int {
		if a.MS != b.MS {
			return cmp.Compare(a.MS, b.MS)
		}
		return cmp.Compare(a.Name, b.Name)
	})
	return rows[:min(len(rows), 5)]
}
func raceUsed(e *Entity, now time.Time) int {
	if e.ach.Race.Day == dailyDate(now) {
		return e.ach.Race.Used
	}
	return 0
}
func (w *World) startRace(e *Entity, now time.Time) string {
	c := w.content.Race
	if c.Daily == 0 || w.instance || w.mapID != "lorencia" {
		return "请前往勇者大陆"
	}
	if e.race != nil {
		return "竞速进行中"
	}
	if e.Dead || e.HP <= 0 || e.riding == 0 || e.riding != w.equippedMount(e).ID || w.trades[e.ID] != nil {
		return "请先骑乘坐骑并结束交易"
	}
	if !nearGate(e.X, e.Y, c.Route[0], c.Radius) {
		return "请回到起点"
	}
	used := raceUsed(e, now)
	if used >= c.Daily {
		return "今日次数已用完"
	}
	next := *e
	next.ach.Race.Day = dailyDate(now)
	next.ach.Race.Used = used + 1
	if w.persistBag(&next) != nil {
		return "保存失败"
	}
	e.ach.Race = next.ach.Race
	e.race = &raceRun{start: now, next: 1}
	return ""
}
func (w *World) tickRace(e *Entity, now time.Time) {
	run, c := e.race, w.content.Race
	if run == nil {
		return
	}
	ms := int(now.Sub(run.start).Milliseconds())
	if e.Dead || e.riding == 0 || w.mapID != "lorencia" || ms > c.Tiers[len(c.Tiers)-1].MS {
		e.race = nil
		w.sendMounts(e, 0, "竞速结束 · 未完赛")
		return
	}
	if ms <= run.splits[run.next-1] || !nearGate(e.X, e.Y, c.Route[run.next], c.Radius) {
		return
	}
	run.splits[run.next] = ms
	run.next++
	if run.next < len(c.Route) {
		w.sendMounts(e, 0, "")
		return
	}
	e.race = nil
	next := *e
	if next.ach.Race.BestMS == 0 || ms < next.ach.Race.BestMS {
		next.ach.Race.BestMS = ms
		next.ach.Race.Splits = run.splits
	}
	for i, t := range c.Tiers {
		if ms <= t.MS {
			next.Gold += t.Gold
			if w.persistWeekly(&next, now, store.WeeklyScore{Race: ms}) != nil {
				w.sendMounts(e, 0, "竞速结算保存失败")
				return
			}
			e.Gold = next.Gold
			e.ach.Race = next.ach.Race
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
			w.sendMounts(e, 0, fmt.Sprintf("%s牌 · %.3f 秒 · 金币 +%d", []string{"金", "银", "铜"}[i], float64(ms)/1000, t.Gold))
			return
		}
	}
}
func (w *World) raceState(e *Entity, now time.Time) any {
	c := w.content.Race
	if c.Daily == 0 {
		return map[string]any{}
	}
	rows := []raceEntry{}
	if w.realm != nil && w.realm.ranks != nil {
		b := w.realm.ranks
		b.mu.RLock()
		rows = b.race
		b.mu.RUnlock()
	}
	target, elapsed := 0, int64(0)
	if r := e.race; r != nil {
		target = r.next
		elapsed = now.Sub(r.start).Milliseconds()
	}
	return map[string]any{"season": w.raceSeasonState(e, now), "rules": c, "used": raceUsed(e, now), "best": e.ach.Race.BestMS, "splits": e.ach.Race.Splits, "board": rows, "next": target, "elapsed": elapsed}
}
