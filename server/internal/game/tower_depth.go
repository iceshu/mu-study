package game

import (
	"fmt"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

// Best is the permanent ledger: legacy clears count, repeats and sweeps never mint.
func towerSeals(best int) int                { return best + 5*(best/10) }
func towerBalance(p store.TowerProgress) int { return towerSeals(p.Best) - p.Spent }
func towerEntry(best int) int                { return best/10*10 + 1 }

// Rotate the dominant threat every ten floors, building both stats over time.
func towerDepth(f int) proto.Affix {
	if f <= towerTop {
		return proto.Affix{}
	}
	tier := (f-1-towerTop)/10 + 1
	a := proto.Affix{HP: 5 * tier, Attack: 2 * tier, Reward: min(100, 5*tier)}
	switch tier % 3 {
	case 1:
		a.Name = "铁壁"
		a.HP += 20
	case 2:
		a.Name = "血怒"
		a.Attack += 12
	case 0:
		a.Name = "灾厄"
		a.HP += 15
		a.Attack += 8
	}
	return a
}

func (c *Content) towerShop() []proto.TowerOffer {
	var offers []proto.TowerOffer
	for _, v := range []struct{ tpl, cost int }{{37, 30}, {38, 120}} {
		it := c.Items[v.tpl]
		if it.Type != "equip" || it.Slot != "ring" {
			continue
		}
		stats := fmt.Sprintf("防御 +%d", it.Def)
		if it.HP > 0 {
			stats += fmt.Sprintf("   生命 +%d", it.HP)
		}
		if it.Atk > 0 {
			stats += fmt.Sprintf("   攻击 +%d   魔攻 +%d", it.Atk, it.Matk)
		}
		offers = append(offers, proto.TowerOffer{Tpl: v.tpl, Cost: v.cost, Name: it.Name, Stats: stats})
	}
	return offers
}

func (w *World) buyTower(e *Entity, tpl int) string {
	for _, o := range w.content.towerShop() {
		if o.Tpl != tpl {
			continue
		}
		if towerBalance(e.tower) < o.Cost {
			return "塔印不足"
		}
		next := *e
		if !w.addItem(&next, Item{TplID: tpl, Count: 1}) {
			return "背包空间不足"
		}
		next.tower.Spent += o.Cost
		if err := w.persistBag(&next); err != nil {
			return "保存失败，请重试"
		}
		*e = next
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		return "兑换成功 · " + o.Name
	}
	return msgBadPayload
}
