package game

import (
	"encoding/json"
	"fmt"
	"os"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type Achievement struct {
	ID      int    `json:"id"`
	Group   string `json:"group"`
	Name    string `json:"name"`
	Metric  string `json:"metric"`
	Goal    int    `json:"goal"`
	Gold    int    `json:"gold"`
	Gems    int    `json:"gems"`
	Title   string `json:"title"`
	Defense int    `json:"defense"`
}
type achievementRow struct {
	Achievement
	Count int  `json:"count"`
	Done  bool `json:"done"`
}

func (a Achievement) bit() uint64 { return 1 << (a.ID - 1) }
func (c *Content) loadAchievements(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	if err := readYAML(path, &c.Achievements); err != nil {
		return err
	}
	var ids uint64
	for _, a := range c.Achievements {
		if a.ID < 1 || a.ID > 64 || ids&a.bit() != 0 || a.Name == "" || a.Group == "" ||
			a.Goal < 1 || a.count(&Entity{}) < 0 || a.Gold < 0 || a.Gold > 10000000 ||
			a.Gems < 0 || a.Gems > 10 || a.Gems > 0 && c.Items[tplBless].Name == "" ||
			a.Defense < 0 || a.Defense > 10 || a.Title == "" && a.Defense != 0 {
			return fmt.Errorf("invalid achievement %d", a.ID)
		}
		ids |= a.bit()
	}
	return nil
}

func (a Achievement) count(e *Entity) int {
	p := &e.ach
	switch a.Metric {
	case "pass", "shop":
		if p.Unlocked&a.bit() != 0 {
			return 1
		}
		return 0
	case "sevenday":
		if p.SevenClaims&sevenBit(36) != 0 {
			return 1
		}
		return 0
	case "rebirth":
		return e.Rebirth
	case "level":
		return e.Level
	case "kills":
		return p.Kills
	case "boss":
		return p.Bosses
	case "enhance":
		return p.Enhance
	case "excellent":
		return p.Excellent
	case "tower":
		return e.tower.Best
	case "wins":
		return p.Wins
	case "rank":
		return p.Rank
	case "market":
		return p.Trades
	case "guild":
		return p.Contribution
	case "dungeon":
		return p.Clears
	case "signin":
		return p.Signs
	case "gold":
		return p.Earned
	case "wings":
		return p.Wings
	}
	return -1
}

func (w *World) title(p store.Achievements) Achievement {
	if p.Title > 0 && w.content != nil {
		for _, a := range w.content.Achievements {
			if a.ID == p.Title && p.Unlocked&a.bit() != 0 && a.Title != "" {
				return a
			}
		}
	}
	return Achievement{}
}

func (w *World) equipTitle(e *Entity, id int) string {
	next := *e
	next.ach.Title = id
	if id != 0 && w.title(next.ach).ID == 0 {
		return "称号尚未解锁"
	}
	if id == e.ach.Title {
		return ""
	}
	w.recompute(&next, false)
	if err := w.persistBag(&next); err != nil {
		return "保存失败，请重试"
	}
	*e = next
	w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
	w.broadcastTitle(e)
	return ""
}

func (w *World) broadcastTitle(e *Entity) {
	change := map[string]any{"id": e.ID, "appearance": w.appearance(e), "title": w.displayTitle(e), "spouse": w.spouseLine(e.AccountID), "rebirth": e.Rebirth}
	for _, id := range w.othersNear(e.X, e.Y, e.ID) {
		w.sendID(id, proto.CmdS2CTitle, 0, change)
	}
}

func (w *World) onAchievement(s *net.Session, f proto.Frame) {
	var q struct {
		Action string
		ID     *int
	}
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil || w.content == nil {
			return
		}
		msg := ""
		if q.Action == "claim_all" {
			fresh, result := w.settleAchievements(e)
			w.sendAchievements(e, f.Seq, fresh, result)
			return
		}
		if q.Action == "equip" && q.ID != nil {
			msg = w.equipTitle(e, *q.ID)
		} else if q.Action == "buy" && q.ID != nil {
			msg = w.buyAchievement(e, *q.ID)
		}
		w.sendAchievements(e, f.Seq, nil, msg)
	})
}

func (w *World) sendAchievements(e *Entity, seq uint32, unlocks []int, msg string) {
	rows := make([]achievementRow, 0, len(w.content.Achievements))
	for _, a := range w.content.Achievements {
		count := a.count(e)
		if a.Metric == "codex" {
			count, _ = w.content.Codex.progress(e, nil)
		}
		rows = append(rows, achievementRow{a, count, e.ach.Unlocked&a.bit() != 0})
	}
	t := w.title(e.ach)
	// The local nameplate reads this field, while peers use S2C_Title.
	// Keep equipped ID and achievement stats intact under the weekly overlay.
	if w.realm != nil {
		if champion := w.realm.ranks.hallTitle(e.AccountID, time.Now()); champion != "" {
			t.Title = champion
		}
	}
	w.send(e, proto.CmdS2CAchievements, seq, map[string]any{
		"shop": w.content.AchievShop.wallet(e),
		"rows": rows, "equipped": t.ID, "title": t.Title, "wall": w.titleWall(e),
		"unlocks": unlocks, "pending": e.ach.PendingGems, "msg": msg,
	})
}

// Coalesce bursts of kills and evaluate only real characters, outside event
// transactions. Persist flags, currency and inventory together before notifying.
func (w *World) tickAchievements(now time.Time) {
	if w.content == nil || len(w.content.Achievements) == 0 || now.Before(w.nextAchievement) {
		return
	}
	w.nextAchievement = now.Add(time.Second)
	for _, id := range w.bySession {
		if e := w.entities[id]; e != nil {
			w.grantCodex(e)
			w.grantAchievements(e)
			w.syncJourney(e, now, false, 0, "")
			w.syncSeven(e, now, false, 0, "")
			w.syncPass(e, now, false, 0, "")
		}
	}
}

func (w *World) grantAchievements(e *Entity) {
	fresh, _ := w.settleAchievements(e)
	if fresh != nil {
		w.sendAchievements(e, 0, fresh, "")
	}
}

// A non-nil slice also reports successful delivery of deferred gems alone.
func (w *World) settleAchievements(e *Entity) ([]int, string) {
	var fresh []int
	gold, gems := 0, 0
	var bits uint64
	for _, a := range w.content.Achievements {
		if a.Metric == "codex" || a.Metric == "shop" || e.ach.Unlocked&a.bit() != 0 {
			continue
		}
		n := a.count(e)
		if a.Metric == "rank" {
			if n == 0 || n > a.Goal {
				continue
			}
		} else if n < a.Goal {
			continue
		}
		fresh = append(fresh, a.ID)
		bits |= a.bit()
		gold += a.Gold
		gems += a.Gems
	}
	if bits == 0 && e.ach.PendingGems == 0 {
		return nil, "暂无待领取奖励，达标后自动发放"
	}
	next := *e
	balance, ok := addGold(e.Gold, gold)
	if !ok {
		return nil, "金币已达上限，请先消费"
	}
	next.Gold = balance
	next.ach.Unlocked |= bits
	if bits != 0 {
		w.recompute(&next, false)
	}
	next.ach.PendingGems += gems
	delivered := 0
	for next.ach.PendingGems > 0 && w.addItem(&next, Item{TplID: tplBless, Count: 1}) {
		next.ach.PendingGems--
		delivered++
	}
	if delivered == 0 && bits == 0 {
		return nil, "背包已满，请腾出空间后领取宝石"
	}
	if err := w.persistBag(&next); err != nil {
		w.log.Warn("achievement grant", "err", err)
		return nil, "保存失败，请重试"
	}
	*e = next
	if delivered > 0 || gold > 0 {
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	}
	w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
	if fresh == nil {
		fresh = []int{}
	}
	msg := fmt.Sprintf("解锁 %d 项 · 金币 +%d · 宝石 +%d", len(fresh), gold, delivered)
	if next.ach.PendingGems > 0 {
		msg += fmt.Sprintf(" · 待领 %d 颗", next.ach.PendingGems)
	}
	return fresh, msg
}
