package game

import (
	"crypto/sha256"
	"encoding/binary"
	"fmt"
	"math"
	"sort"
	"time"

	"mirserver/internal/proto"
)

// Bind roles to the live class, not a client claim or a stale party report.
func raidRole(class int) string {
	switch class {
	case 1, 4:
		return "tank"
	case 3, 6:
		return "healer"
	case 2, 5, 7, 8:
		return "dps"
	}
	return ""
}

func validateRaid(team []*Entity) string {
	if len(team) < 4 || len(team) > partyMax {
		return "团队副本需要 4 至 10 人"
	}
	seen := map[int64]bool{}
	counts := map[string]int{}
	for _, e := range team {
		if e == nil || e.AccountID <= 0 || seen[e.AccountID] {
			return "无效或重复的团员"
		}
		seen[e.AccountID] = true
		role := raidRole(e.Class)
		if role == "" {
			return e.Name + " · 无效团本职责"
		}
		counts[role]++
	}
	if counts["tank"] < 1 || counts["tank"] > 2 {
		return "需要 1–2 名坦克"
	}
	if counts["healer"] < 1 || counts["healer"] > 2 {
		return "需要 1–2 名治疗"
	}
	if counts["dps"] == 0 {
		return "至少需要 1 名输出"
	}
	return ""
}

// Last quarter of the shared fight clock: a raid-wide pulse every ten
// seconds, starting at 5% max HP and gaining five points per stack.
func (d *dungeonRun) rage(now time.Time) (int, int) {
	elapsed := now.Sub(d.ends.Add(-time.Duration(d.cfg.Seconds) * time.Second / 4))
	if elapsed < 0 {
		return int(math.Ceil((-elapsed).Seconds())), 0
	}
	return 0, 1 + int(elapsed/(10*time.Second))
}
func (w *World) pulseRaid(players []*Entity, now time.Time) {
	d := w.dungeon
	_, stack := d.rage(now)
	for d.pulses < stack {
		d.pulses++
		for _, e := range players {
			if !e.Dead {
				w.resolveDamage(nil, e, 0, max(1, e.MaxHP*min(100, 5*d.pulses)/100), now, false, false, false)
			}
		}
	}
}

// Owned by the instance world loop. Freeze the seat list and reward date at
// victory; reconnecting changes neither the ballot nor the weekly lock.
type raidCouncil struct {
	check        int64
	clear, until time.Time
	ids          []int64
	votes        map[int64]proto.CouncilRoll
	winner       int64
}

func (w *World) openCouncil(players []*Entity, now time.Time) {
	d := w.dungeon
	c := &raidCouncil{check: w.allocID(), clear: now, until: now.Add(30 * time.Second), votes: map[int64]proto.CouncilRoll{}}
	for _, e := range players {
		if _, ok := d.seats[e.AccountID]; ok {
			c.votes[e.AccountID] = proto.CouncilRoll{Name: e.Name}
		}
	}
	for id, offline := range d.seats {
		if offline != nil {
			c.votes[id] = proto.CouncilRoll{Name: offline.Name}
		}
		c.ids = append(c.ids, id)
	}
	sort.Slice(c.ids, func(i, j int) bool { return c.ids[i] < c.ids[j] })
	d.council = c
	d.nextPush = time.Time{}
}
func (c *raidCouncil) vote(id int64, q proto.DungeonRequest, now time.Time) bool {
	v, ok := c.votes[id]
	if !ok || q.Check != c.check || !now.Before(c.until) || v.Choice != "" || (q.Action != "roll" && q.Action != "pass") {
		return false
	}
	v.Choice = q.Action
	if q.Action == "roll" {
		seed := sha256.Sum256([]byte(fmt.Sprintf("%d:%d:%d", c.clear.UnixNano(), c.check, id)))
		v.Roll = 1 + int(binary.BigEndian.Uint32(seed[:4])%100)
	}
	c.votes[id] = v
	return true
}
func (c *raidCouncil) resolve(now time.Time) bool {
	var best int
	var winner int64
	for _, id := range c.ids {
		v := c.votes[id]
		if v.Choice == "" {
			if now.Before(c.until) {
				return false
			}
			v.Choice = "pass"
			c.votes[id] = v
		}
		// Ascending account order breaks ties independently of packet order.
		if v.Roll > best {
			best, winner = v.Roll, id
		}
	}
	c.winner = winner
	return true
}
func (c *raidCouncil) describe(s *proto.DungeonState, id int64, now time.Time) {
	s.Check = c.check
	s.Ready = c.votes[id].Choice != ""
	s.Seconds = max(0, int(math.Ceil(c.until.Sub(now).Seconds())))
	for _, k := range c.ids {
		s.Rolls = append(s.Rolls, c.votes[k])
	}
	s.Winner = c.votes[c.winner].Name
}
