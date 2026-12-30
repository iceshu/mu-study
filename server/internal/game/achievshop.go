package game

import (
	"fmt"
	"math/bits"
	"os"

	"mirserver/internal/proto"
)

type achievementOffer struct {
	ID      int    `json:"id"`
	Tier    int    `json:"tier"`
	Cost    int    `json:"cost"`
	Gems    int    `json:"gems"`
	Title   string `json:"title"`
	Defense int    `json:"defense"`
}

type achievementShop struct {
	Tiers  []int              `json:"tiers"`
	Offers []achievementOffer `json:"offers"`
}

type achievementWallet struct {
	achievementShop
	Lifetime int `json:"lifetime"`
	Balance  int `json:"balance"`
	Tier     int `json:"tier"`
}

// Permanent bits 1..60 earn ten points each, including pre-shop unlocks.
// Reserve the high four even when the shop is disabled or offers rotate.
const earnedMask uint64 = 1<<60 - 1

func (c *Content) loadAchievementShop(path string) error {
	for _, a := range c.Achievements {
		if a.ID > 60 {
			return fmt.Errorf("achievement %d reserved for shop", a.ID)
		}
	}
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var shop achievementShop
	if err := readYAML(path, &shop); err != nil {
		return err
	}
	if len(shop.Tiers) == 0 || len(shop.Tiers) > 4 || shop.Tiers[0] != 0 || len(shop.Offers) == 0 {
		return fmt.Errorf("invalid achievement shop catalog")
	}
	maxPoints := len(c.Achievements) * 10
	for i, n := range shop.Tiers {
		if i > 0 && (n <= shop.Tiers[i-1] || n > maxPoints) {
			return fmt.Errorf("invalid achievement tier %d", n)
		}
	}
	seen := map[int]bool{}
	for _, o := range shop.Offers {
		if seen[o.ID] || o.Cost < 1 || o.Cost > maxPoints || o.Tier < 1 || o.Tier > len(shop.Tiers) {
			return fmt.Errorf("invalid achievement offer %d", o.ID)
		}
		seen[o.ID] = true
		if o.Title == "" {
			if o.ID < 1 || o.ID > 60 || o.Gems < 1 || o.Gems > 10 || o.Defense != 0 || c.Items[tplBless].Name == "" {
				return fmt.Errorf("invalid gem offer %d", o.ID)
			}
			continue
		}
		if o.ID < 61 || o.ID > 64 || o.Gems != 0 || o.Defense < 0 || o.Defense > 10 || len([]rune(o.Title)) > 8 {
			return fmt.Errorf("invalid title offer %d", o.ID)
		}
		c.Achievements = append(c.Achievements, Achievement{ID: o.ID, Group: "点数商店", Metric: "shop", Name: fmt.Sprintf("%d 点", o.Cost), Goal: 1, Title: o.Title, Defense: o.Defense})
	}
	c.AchievShop = shop
	return nil
}

func (s achievementShop) wallet(e *Entity) achievementWallet {
	n := bits.OnesCount64(e.ach.Unlocked&earnedMask) * 10
	v := achievementWallet{achievementShop: s, Lifetime: n, Balance: n - e.ach.PointsSpent}
	for _, threshold := range s.Tiers {
		if n < threshold {
			break
		}
		v.Tier++
	}
	return v
}

func (w *World) buyAchievement(e *Entity, id int) string {
	if e.Dead || e.HP <= 0 || w.trades[e.ID] != nil {
		return "死亡或交易中无法兑换"
	}
	v := w.content.AchievShop.wallet(e)
	for _, o := range v.Offers {
		if o.ID != id {
			continue
		}
		if v.Tier < o.Tier {
			return "累计成就点不足"
		}
		if v.Balance < o.Cost {
			return "可用成就点不足"
		}
		next := *e
		next.ach.PointsSpent += o.Cost
		if o.Title != "" {
			bit := Achievement{ID: id}.bit()
			if next.ach.Unlocked&bit != 0 {
				return "已收藏该称号"
			}
			next.ach.Unlocked |= bit
			w.recompute(&next, false)
		} else if !w.addItem(&next, Item{TplID: tplBless, Count: o.Gems}) {
			return "背包空间不足"
		}
		if err := w.persistBag(&next); err != nil {
			return "保存失败，请重试"
		}
		*e = next
		if o.Title != "" {
			w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
			return "称号已收入称号墙"
		}
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		return "祝福宝石已放入背包"
	}
	return "商品不存在"
}
