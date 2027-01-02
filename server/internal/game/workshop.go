package game

import (
	"fmt"
	"mirserver/internal/store"
	"time"
)

const (
	gatherJob = iota
	forgeJob
	gearJob
)

var workshopJobs = [...]struct {
	name, reward string
	goal         int
}{
	gatherJob: {"采集矿石或药草", "药草 ×2", 3},
	forgeJob:  {"成功打造任意配方", "赤铜矿 ×5", 1},
	gearJob:   {"成功打造装备", "幻彩晶核 ×1", 2},
}

func workshopDay(a *store.Achievements, now time.Time) store.WorkshopDay {
	day := dailyDate(now)
	if a.Workshop.Day != day {
		return store.WorkshopDay{Day: day}
	}
	return a.Workshop
}

func advanceJob(a *store.Achievements, now time.Time, job int) {
	d := workshopDay(a, now)
	d.Progress[job] = min(workshopJobs[job].goal, d.Progress[job]+1)
	a.Workshop = d
}

func workshopBoard(a *store.Achievements, now time.Time) []map[string]any {
	d := workshopDay(a, now)
	rows := make([]map[string]any, len(workshopJobs))
	for i, j := range workshopJobs {
		rows[i] = map[string]any{"id": i + 1, "name": j.name, "reward": j.reward, "goal": j.goal, "progress": d.Progress[i], "claimed": d.Claimed[i]}
	}
	return rows
}

func (w *World) claimJob(e *Entity, id int, now time.Time) string {
	if e.Dead || w.instance || w.trades[e.ID] != nil || petrified(e, now) {
		return "当前状态无法领奖"
	}
	if id < 1 || id > len(workshopJobs) {
		return msgBadPayload
	}
	i := id - 1
	next := *e
	d := workshopDay(&next.ach, now)
	if d.Claimed[i] {
		return "今日已领取"
	}
	if d.Progress[i] < workshopJobs[i].goal {
		return "委托尚未完成"
	}
	d.Claimed[i] = true
	next.ach.Workshop = d
	switch i {
	case gatherJob:
		next.ach.Garden.Herbs += 2
	case forgeJob:
		next.ach.Mining.Stock[0] += 5
	case gearJob:
		next.ach.Mining.Stock[3]++
	}
	// A claim is not a paid craft and must not advance the season.
	if err := w.persistBag(&next); err != nil {
		return "保存失败，请重试"
	}
	*e = next
	return fmt.Sprintf("委托奖励 · %s", workshopJobs[i].reward)
}
