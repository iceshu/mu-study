package game

import (
	"encoding/json"
	"fmt"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

const journalRolls = 2

// Indexed by Lorencia monster template. Zero points to the tavern.
var huntingGrounds = [...]Point{{50, 53}, {50, 68}, {50, 92}, {22, 70}, {50, 30}, {18, 18}, {88, 40}, {12, 12}, {88, 12}}

type journalRequest struct {
	Action, Day         string
	Slot, Target, Rolls int
}

type journalRow struct {
	Title  string `json:"title"`
	Detail string `json:"detail"`
	Target int    `json:"target"`
	Count  int    `json:"count"`
	Goal   int    `json:"goal"`
	Gold   int    `json:"gold"`
	X      int    `json:"x"`
	Y      int    `json:"y"`
	Action string `json:"action"`
}

func resetJournal(j *store.Journal, now time.Time) {
	day := dailyDate(now)
	if day == j.Day {
		return
	}
	*j = store.Journal{Day: day, Secrets: j.Secrets}
	offset := int(now.Add(8*time.Hour).Unix() / 86400)
	for i := range j.Jobs {
		j.Jobs[i].Target = 1 + (offset+i*2)%6
	}
}

func huntGoal(id int) int { return 3 + id }

var legs = [...]struct {
	title, detail      string
	target, goal, gold int
}{
	{"起程 · 南门货运", "酒吧老板接镖，亲自送达", 0, 1, 2500},
	{"断后 · 清理龙巢", "击败终点附近的幼龙兽", 2, 4, 4000},
	{"终程 · 加急密函", "亲自送达白银或黄金镖车", 0, 1, 8500},
}
var secrets = [...]struct {
	hint, title        string
	target, goal, gold int
}{
	{"东境的巫师藏着一封信", "亡者来信", 8, 5, 9000},
	{"送达时保住九成镖车耐久", "无瑕车辙", 7, 6, 12000},
}

func (w *World) journalRows(j store.Journal) []journalRow {
	rows := make([]journalRow, 0, 6)
	add := func(title, detail string, id, count, goal, gold int, action string) {
		p := huntingGrounds[id]
		rows = append(rows, journalRow{title, detail, id, count, goal, gold, p.X, p.Y, action})
	}
	status := func(count, goal int, paid bool) string {
		if paid {
			return "paid"
		}
		if count >= goal {
			return "claim"
		}
		return "go"
	}
	for _, s := range j.Jobs {
		id := s.Target
		a := status(s.Count, huntGoal(id), s.Paid)
		if !s.Accepted {
			a = "accept"
		}
		add(w.content.Monsters[id].Name, "勇者大陆", id, s.Count, huntGoal(id), 1500+id*500, a)
	}
	if j.Leg < len(legs) {
		l := legs[j.Leg]
		add(fmt.Sprintf("%d/3  %s", j.Leg+1, l.title), l.detail, l.target, j.Progress, l.goal, l.gold, status(j.Progress, l.goal, false))
	} else {
		add("三程送达", "明日再会", 0, 1, 1, 0, "paid")
	}
	for i, s := range j.Secrets {
		q := secrets[i]
		if !s.Accepted {
			add("未解之谜", q.hint, 0, 0, 0, 0, "hidden")
			continue
		}
		add(q.title, "击败"+w.content.Monsters[q.target].Name, q.target, s.Count, q.goal, q.gold, status(s.Count, q.goal, s.Paid))
	}
	return rows
}
func (w *World) journalState(j store.Journal, msg string) map[string]any {
	rows := w.journalRows(j)
	return map[string]any{"day": j.Day, "rolls": j.Rolls, "remaining": journalRolls - j.Rolls, "rows": rows, "msg": msg}
}

// Only regular overworld kills and the driver's committed delivery count.
// A delivery is staged on the same entity copy as the cart payout.
func journalEvent(j *store.Journal, now time.Time, monster, tier int, intact bool) string {
	resetJournal(j, now)
	msg := ""
	advance := func(count *int, goal int) {
		if *count < goal {
			*count++
			if *count == goal {
				msg = "委托完成 · 任务日志中领取奖励"
			}
		}
	}
	for i, s := range j.Jobs {
		if s.Accepted && s.Target == monster {
			advance(&j.Jobs[i].Count, huntGoal(monster))
		}
	}
	if j.Leg < len(legs) && (j.Leg == 0 && tier > 0 || j.Leg == 1 && monster == 2 || j.Leg == 2 && tier >= 2) {
		advance(&j.Progress, legs[j.Leg].goal)
	}
	for i, q := range secrets {
		s := &j.Secrets[i]
		if !s.Accepted && (i == 0 && monster == 6 || i == 1 && intact && tier > 0) {
			s.Accepted = true
			msg = "发现秘闻 · " + q.title
		} else if s.Accepted && monster == q.target {
			advance(&s.Count, q.goal)
		}
	}
	return msg
}

func (w *World) journalKill(e, m *Entity, now time.Time) {
	if w.instance || w.mapID != "lorencia" || m.SpawnIdx < 0 || m.TplID < 1 || m.TplID > 8 || e.Dead {
		return
	}
	before := e.ach.Journal
	msg := journalEvent(&e.ach.Journal, now, m.TplID, 0, false)
	if before != e.ach.Journal {
		e.dirty = true
		w.send(e, proto.CmdS2CJournal, 0, w.journalState(e.ach.Journal, msg))
	}
}

func (w *World) journalAction(e *Entity, r journalRequest, now time.Time) string {
	resetJournal(&e.ach.Journal, now)
	if r.Action == "info" {
		return ""
	}
	if e.Dead || w.trades[e.ID] != nil {
		return "死亡或交易中无法操作"
	}
	next := *e
	j := &next.ach.Journal
	if r.Day != j.Day || r.Rolls != j.Rolls || r.Slot < 0 || r.Slot >= 6 {
		return "委托已更新"
	}
	row := w.journalRows(*j)[r.Slot]
	if r.Target != row.Target {
		return "目标已变更"
	}
	msg := "已接受委托"
	switch r.Action {
	case "roll":
		if row.Action != "accept" || j.Rolls >= journalRolls {
			return "无法换单"
		}
		// Walk the pool past all currently posted targets. Other slots never move.
		used := [7]bool{}
		for _, s := range j.Jobs {
			used[s.Target] = true
		}
		id := row.Target
		for used[id] {
			id = id%6 + 1
		}
		j.Jobs[r.Slot] = store.JournalSlot{Target: id}
		j.Rolls++
		msg = "新委托已张贴"
	case "accept":
		if row.Action != "accept" {
			return "无法接取"
		}
		j.Jobs[r.Slot].Accepted = true
	case "claim":
		if row.Action != "claim" {
			return "尚未完成或已领取"
		}
		gold, ok := addGold(next.Gold, row.Gold)
		if !ok {
			return "金币已达上限"
		}
		next.Gold = gold
		next.ach.Earned += row.Gold
		switch {
		case r.Slot < 3:
			j.Jobs[r.Slot].Paid = true
		case r.Slot == 3:
			j.Leg++
			j.Progress = 0
		default:
			j.Secrets[r.Slot-4].Paid = true
		}
		msg = fmt.Sprintf("金币 +%d", row.Gold)
	default:
		return msgBadPayload
	}
	if w.persistBag(&next) != nil {
		return "保存失败，请重试"
	}
	*e = next
	if r.Action == "claim" {
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	}
	return msg
}

func (w *World) onJournal(s *net.Session, f proto.Frame) {
	var r journalRequest
	if json.Unmarshal(f.Payload, &r) != nil {
		return
	}
	w.post(func(w *World) {
		if e := w.playerOf(s); e != nil && w.content != nil {
			msg := w.journalAction(e, r, time.Now())
			w.send(e, proto.CmdS2CJournal, f.Seq, w.journalState(e.ach.Journal, msg))
		}
	})
}
