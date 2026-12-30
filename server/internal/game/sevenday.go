package game

import (
	"encoding/json"
	"fmt"
	"math/bits"
	"os"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

const sevenTitle = 51

type SevenReward struct {
	Gold  int    `json:"gold"`
	Gems  int    `json:"gems"`
	Title string `json:"title"`
}
type sevenGoal struct {
	ID          int    `json:"id"`
	Name        string `json:"name"`
	Metric      string `json:"metric"`
	Goal        int    `json:"goal"`
	SevenReward `yaml:",inline"`
}
type SevenConfig struct {
	Goals        []sevenGoal
	Bonus, Grand SevenReward
}

func (c *Content) loadSeven(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	s := &c.Seven
	if err := readYAML(path, s); err != nil {
		return err
	}
	valid := func(r SevenReward) bool { return r.Gold > 0 && r.Gold <= 10000000 && r.Gems >= 0 && r.Gems <= 10 }
	if len(s.Goals) != 28 || !valid(s.Bonus) || s.Bonus.Title != "" || !valid(s.Grand) || s.Grand.Title == "" || s.Grand.Gems == 0 || c.Items[tplBless].Name == "" {
		return fmt.Errorf("sevenday.yaml: invalid rewards or goal count")
	}
	for i, g := range s.Goals {
		if g.ID != i+1 || g.Name == "" || g.Goal < 1 || g.Metric == "rank" || g.Metric == "sevenday" ||
			g.count(&Entity{}) < 0 || !valid(g.SevenReward) || g.Title != "" || g.Gems != 0 ||
			((g.Metric == "friend" || g.Metric == "gem") && g.Goal != 1) {
			return fmt.Errorf("sevenday.yaml: invalid goal %d", i+1)
		}
	}
	for _, a := range c.Achievements {
		if a.ID == sevenTitle {
			return fmt.Errorf("reserved seven day title id %d", sevenTitle)
		}
	}
	c.Achievements = append(c.Achievements, Achievement{ID: sevenTitle, Name: "七日目标", Group: "成长", Metric: "sevenday", Goal: 1, Title: s.Grand.Title})
	return nil
}
func (w *World) sevenEnabled() bool { return w.content != nil && len(w.content.Seven.Goals) == 28 }
func sevenBit(id int) uint64        { return 1 << (id - 1) }
func sevenDay(start int64, now time.Time) int {
	// Compare civil dates rather than elapsed 24-hour periods.
	serial := func(t time.Time) int64 {
		y, m, d := t.In(shanghai).Date()
		return time.Date(y, m, d, 0, 0, 0, 0, time.UTC).Unix() / 86400
	}
	if start <= 0 {
		return 1
	}
	return min(7, max(1, 1+int(serial(now)-serial(time.Unix(start, 0)))))
}
func (g sevenGoal) count(e *Entity) int {
	switch g.Metric {
	case "friend":
		if e.ach.HasFriend {
			return 1
		}
	case "gem":
		if e.ach.Socketed {
			return 1
		}
	case "enhance":
		// Legacy equipped gear is evidence for these goals only, not a
		// reason to award unrelated lifetime forging achievements.
		return max(e.ach.Enhance, e.ach.SevenGear)
	case "mount":
		return bits.OnesCount8(e.mounts.Owned)
	case "sprite":
		n := 0
		for _, lv := range e.sprites.Levels {
			if lv > 0 {
				n++
			}
		}
		return n
	case "level":
		if e.Rebirth > 0 {
			return g.Goal
		}
		return e.Level
	default:
		return Achievement{Metric: g.Metric}.count(e)
	}
	return 0
}

// Backfill evidence that predates lifetime counters. Once observed, removing a
// friend or taking out a stone does not revoke progress.
func (w *World) observeFriend(e *Entity) {
	if !e.ach.HasFriend && w.realm != nil && w.realm.friends != nil {
		b := w.realm.friends
		b.Lock()
		u := b.users[e.AccountID]
		found := u != nil && u.count() > 0
		b.Unlock()
		if found {
			e.ach.HasFriend = true
			e.dirty = true
		}
	}
}
func (w *World) observeSeven(e *Entity) {
	w.observeFriend(e)
	inspect := func(it Item) {
		if it.Level > e.ach.SevenGear {
			e.ach.SevenGear = it.Level
			e.dirty = true
		}
		if !e.ach.Socketed {
			for _, code := range it.Exc {
				if w.gemID(code) > 0 {
					e.ach.Socketed = true
					e.dirty = true
					break
				}
			}
		}
	}
	for _, it := range e.Inv {
		inspect(it)
	}
	for _, it := range e.Equip {
		inspect(it)
	}
}

type sevenProgress struct {
	Day           int
	Counts        [36]int
	Claims, Ready uint64
}
type sevenRow struct {
	sevenGoal
	Day     int  `json:"day"`
	Count   int  `json:"count"`
	Claimed bool `json:"claimed"`
	Ready   bool `json:"ready"`
}

func (s *SevenConfig) goal(id int) (sevenGoal, int) {
	if id <= 28 {
		return s.Goals[id-1], 1 + (id-1)/4
	}
	if id <= 35 {
		return sevenGoal{ID: id, Name: "领取当日四项目标", Goal: 4, SevenReward: s.Bonus}, id - 28
	}
	return sevenGoal{ID: id, Name: "领取七日奖励", Goal: 7, SevenReward: s.Grand}, 7
}
func (w *World) sevenProgress(e *Entity, now time.Time) sevenProgress {
	p := sevenProgress{Day: sevenDay(e.ach.SevenStart, now), Claims: e.ach.SevenClaims}
	for i := range p.Counts {
		id := i + 1
		g, day := w.content.Seven.goal(id)
		switch {
		case id <= 28:
			p.Counts[i] = min(g.Goal, g.count(e))
		case id <= 35:
			p.Counts[i] = bits.OnesCount64((p.Claims >> (4 * (day - 1))) & 15)
		default:
			p.Counts[i] = bits.OnesCount64((p.Claims >> 28) & 127)
		}
		if p.Claims&sevenBit(id) != 0 {
			p.Counts[i] = g.Goal
		} else if day <= p.Day && p.Counts[i] >= g.Goal {
			p.Ready |= sevenBit(id)
		}
	}
	return p
}
func (w *World) syncSeven(e *Entity, now time.Time, force bool, seq uint32, msg string) {
	if !w.sevenEnabled() {
		return
	}
	if force {
		w.observeSeven(e)
	} else if !e.ach.HasFriend {
		w.observeFriend(e)
	}
	p := w.sevenProgress(e, now)
	if !force && p == e.sevenSent {
		return
	}
	e.sevenSent = p
	w.send(e, proto.CmdS2CSevenDay, seq, w.content.Seven.state(p, msg))
}

func (s *SevenConfig) state(p sevenProgress, msg string) map[string]any {
	rows := make([]sevenRow, len(p.Counts))
	for i, n := range p.Counts {
		id := i + 1
		g, day := s.goal(id)
		rows[i] = sevenRow{g, day, n, p.Claims&sevenBit(id) != 0, p.Ready&sevenBit(id) != 0}
	}
	return map[string]any{"day": p.Day, "rows": rows, "claimable": p.Ready != 0, "msg": msg}
}
func (w *World) claimSeven(e *Entity, id int, now time.Time) string {
	if !w.sevenEnabled() || id < 1 || id > 36 {
		return "无效目标"
	}
	if e.Dead || w.trades[e.ID] != nil {
		return "请复活或结束交易后再领取"
	}
	p := w.sevenProgress(e, now)
	if p.Claims&sevenBit(id) != 0 {
		return "已领取"
	}
	if p.Ready&sevenBit(id) == 0 {
		return "目标尚未达成或开放"
	}
	next := *e
	if msg := w.stageSeven(&next, id); msg != "" {
		return msg
	}
	return w.commitSeven(e, next, id)
}

func (w *World) stageSeven(e *Entity, id int) string {
	g, _ := w.content.Seven.goal(id)
	next := *e
	gold, ok := addGold(e.Gold, g.Gold)
	if !ok {
		return "金币已达上限"
	}
	next.Gold = gold
	next.ach.SevenClaims |= sevenBit(id)
	if g.Gems > 0 && !w.addItem(&next, Item{TplID: tplBless, Count: g.Gems}) {
		return msgBagFull
	}
	if id == 36 {
		next.ach.Unlocked |= Achievement{ID: sevenTitle}.bit()
		w.recompute(&next, false)
	}
	*e = next
	return ""
}

func (w *World) commitSeven(e *Entity, next Entity, id int) string {
	if err := w.persistBag(&next); err != nil {
		w.log.Warn("seven day claim", "id", id, "err", err)
		return "保存失败，请重试"
	}
	*e = next
	w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
	if id == 36 {
		w.sendAchievements(e, 0, []int{sevenTitle}, "")
	}
	return ""
}
func (w *World) onSevenDay(s *net.Session, f proto.Frame) {
	var q struct {
		Action string
		ID     int
	}
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil {
			return
		}
		if !w.sevenEnabled() {
			w.send(e, proto.CmdS2CSevenDay, f.Seq, map[string]string{"msg": "七日目标暂未开放"})
			return
		}
		msg := ""
		if q.Action == "claim" {
			msg = w.claimSeven(e, q.ID, time.Now())
			if msg == "" {
				msg = "奖励已领取"
			}
		}
		w.syncSeven(e, time.Now(), true, f.Seq, msg)
	})
}
