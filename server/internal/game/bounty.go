package game

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type BountyOffer struct {
	ID        int    `json:"id"`
	Kind      string `json:"kind"`
	Title     string `json:"title"`
	Objective string `json:"objective"`
	Target    int    `json:"-"`
	Tier      int    `json:"tier"`
	Goal      int    `json:"goal"`
	Gold      int    `json:"gold"`
	Points    int    `json:"points"`
}

type BountyConfig struct {
	Limit, Refreshes, Step int
	Ranks                  []string
	Offers                 []BountyOffer
	pools                  [3][]int
	byID                   map[int]BountyOffer
}

func (c *Content) loadBounty(dir string) error {
	path := filepath.Join(dir, "bounty.yaml")
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	b := &c.Bounty
	if err := readYAML(path, b); err != nil {
		return err
	}
	if b.Limit < 1 || b.Limit > 3 || b.Refreshes < 1 || b.Step < 1 || len(b.Ranks) == 0 {
		return fmt.Errorf("bounty.yaml: invalid limits or ranks")
	}
	b.byID = make(map[int]BountyOffer)
	for _, o := range b.Offers {
		slot, ok := map[string]int{"elite": 0, "boss": 1, "collect": 2}[o.Kind]
		_, item := c.Items[o.Target]
		if !ok || (slot == 2 && !item) || (slot != 2 && o.Target != 0) || o.ID < 1 || b.byID[o.ID].ID != 0 || o.Title == "" || o.Objective == "" || o.Goal < 1 || o.Tier < 1 || o.Tier > 3 || o.Gold < 1 || o.Gold > 1000000 || o.Points < 1 || o.Points > 1000 {
			return fmt.Errorf("bounty.yaml: invalid offer %d", o.ID)
		}
		b.byID[o.ID] = o
		b.pools[slot] = append(b.pools[slot], o.ID)
	}
	for _, p := range b.pools {
		if len(p) <= b.Refreshes {
			return fmt.Errorf("bounty.yaml: not enough distinct offers for refresh")
		}
	}
	return nil
}

type bountyRequest struct {
	Action, Date string
	Refresh, ID  int
}
type bountyRow struct {
	BountyOffer
	Count    int          `json:"count"`
	Accepted bool         `json:"accepted"`
	Claimed  bool         `json:"claimed"`
	Next     *BountyOffer `json:"next,omitempty"`
}

func (b *BountyConfig) rotate(p *store.BountyProgress, now time.Time) {
	date := dailyDate(now)
	if p.Date != date {
		*p = store.BountyProgress{Date: date, Points: p.Points}
	}
	day := int(now.In(shanghai).Add(8*time.Hour).Unix() / 86400)
	for i, pool := range b.pools {
		if !p.Slots[i].Accepted {
			p.Slots[i] = store.BountySlot{ID: pool[(day+p.Refresh+i)%len(pool)]}
		}
	}
}
func acceptedBounties(p store.BountyProgress) int {
	n := 0
	for _, s := range p.Slots {
		if s.Accepted {
			n++
		}
	}
	return n
}
func (b *BountyConfig) tier(points int) int {
	return min(points/b.Step, len(b.Ranks)-1)
}

func (b *BountyConfig) state(p store.BountyProgress, msg string) map[string]any {
	rows := make([]bountyRow, 0, 3)
	accepted := acceptedBounties(p)
	for i, s := range p.Slots {
		row := bountyRow{BountyOffer: b.byID[s.ID], Count: s.Count, Accepted: s.Accepted, Claimed: s.Claimed}
		if !s.Accepted && accepted < b.Limit && p.Refresh < b.Refreshes {
			// One refresh advances each open slot by one in its own daily pool.
			pool := b.pools[i]
			for j, id := range pool {
				if id == s.ID {
					next := b.byID[pool[(j+1)%len(pool)]]
					row.Next = &next
					break
				}
			}
		}
		rows = append(rows, row)
	}
	return map[string]any{"date": p.Date, "refresh": p.Refresh, "remaining": b.Refreshes - p.Refresh, "limit": b.Limit, "accepted": accepted, "rank": b.Ranks[b.tier(p.Points)], "points": p.Points, "rows": rows, "msg": msg}
}
func (w *World) bountyEvent(e *Entity, kind string, target, count int, now time.Time) {
	if w.content == nil || w.content.Bounty.Limit == 0 || e.bounty.Date != dailyDate(now) {
		return
	}
	b := &w.content.Bounty
	for i, s := range e.bounty.Slots {
		o := b.byID[s.ID]
		if s.Accepted && !s.Claimed && o.Kind == kind && o.Target == target && s.Count < o.Goal {
			e.bounty.Slots[i].Count = min(o.Goal, s.Count+count)
			e.dirty = true
			w.send(e, proto.CmdS2CBounty, 0, b.state(e.bounty, ""))
			return
		}
	}
}

// The board is value-only: save the claim marker, rank and gold together before publishing.
func (w *World) bountyAction(e *Entity, r bountyRequest, now time.Time) string {
	b := &w.content.Bounty
	b.rotate(&e.bounty, now)
	if r.Action == "info" {
		return ""
	}
	if r.Date != e.bounty.Date || r.Refresh != e.bounty.Refresh {
		return "悬赏已更新"
	}
	next := *e
	p := &next.bounty
	msg := ""
	switch r.Action {
	case "refresh":
		if p.Refresh >= b.Refreshes || acceptedBounties(*p) >= b.Limit {
			return "无法刷新"
		}
		p.Refresh++
		b.rotate(p, now)
		msg = "已刷新未接取悬赏"
	case "accept", "claim":
		var slot *store.BountySlot
		for i, s := range p.Slots {
			if s.ID == r.ID {
				slot = &p.Slots[i]
			}
		}
		o, ok := b.byID[r.ID]
		if slot == nil || !ok {
			return "悬赏不存在"
		}
		if r.Action == "accept" {
			if slot.Accepted || acceptedBounties(*p) >= b.Limit {
				return "无法接取"
			}
			slot.Accepted = true
			msg = "已接取 · " + o.Title
		} else {
			if !slot.Accepted || slot.Claimed || slot.Count < o.Goal {
				return "尚未完成或已领取"
			}
			gold, ok := addGold(e.Gold, o.Gold)
			if !ok {
				return "金币已达上限"
			}
			next.Gold = gold
			next.ach.Earned += o.Gold
			p.Points += o.Points
			slot.Claimed = true
			msg = fmt.Sprintf("金币 +%d  ·  声望 +%d", o.Gold, o.Points)
		}
	default:
		return "无效操作"
	}
	var err error
	if r.Action == "claim" {
		err = w.persistCountSeason(&next, now, store.BountySeason, w.content.BountySeason)
	} else {
		err = w.persistBag(&next)
	}
	if err != nil {
		return "保存失败，请重试"
	}
	*e = next
	if r.Action == "claim" {
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	}
	return msg
}
func (w *World) onBounty(s *net.Session, f proto.Frame) {
	var r bountyRequest
	if json.Unmarshal(f.Payload, &r) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil || w.content == nil || w.content.Bounty.Limit == 0 {
			return
		}
		now := time.Now()
		msg := w.bountyAction(e, r, now)
		state := w.content.Bounty.state(e.bounty, msg)
		state["season"] = w.bountySeasonBoard(e.AccountID, now)
		w.send(e, proto.CmdS2CBounty, f.Seq, state)
	})
}
