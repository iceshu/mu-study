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

type CraftConfig struct {
	Levelup int
	Recipes []craftRecipe
}
type craftRecipe struct {
	ID, Level, Item, Count, Success, Crit int
	Ore, Ores, Herbs, Fish, FishQty       int
}

func validIngredient(slot, qty, slots int) bool {
	return slot == 0 && qty == 0 || slot >= 1 && slot <= min(4, slots) && qty >= 1 && qty <= 100
}

func (c *Content) loadCraft(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) && c.Items[tplTreasure].Name == "" {
		return nil
	}
	r := &c.Craft
	if err := readYAML(path, r); err != nil {
		return err
	}
	if r.Levelup < 1 || r.Levelup > 100 || len(r.Recipes) == 0 || len(r.Recipes) > 5 {
		return fmt.Errorf("craft.yaml: invalid progression or list size")
	}
	seen := map[int]bool{}
	starter := false
	for _, v := range r.Recipes {
		t := c.Items[v.Item]
		gear := len(excPool(t)) >= 2 && v.Count == 1
		stack := t.Type == "hp" || t.Type == "mp" || t.Type == "jewel"
		valid := v.Item == 0 && c.Farm.Seconds > 0 || t.Name != "" && (stack || gear)
		if !valid || v.ID < 1 || seen[v.ID] || v.Level < 1 || v.Level > 10 || v.Count < 1 || v.Count > 20 ||
			v.Success < 1 || v.Success > 100 || v.Crit < 0 || v.Crit > 100 ||
			!validIngredient(v.Ore, v.Ores, len(c.Mining.Recipes)) || !validIngredient(v.Fish, v.FishQty, len(c.Fishing.Species)) ||
			v.Herbs < 0 || v.Herbs > 100 || v.Ores+v.FishQty+v.Herbs == 0 {
			return fmt.Errorf("craft.yaml: invalid recipe %v", v)
		}
		seen[v.ID] = true
		starter = starter || v.Level == 1
	}
	if !starter {
		return fmt.Errorf("craft.yaml: missing starter recipe")
	}
	return nil
}
func (r CraftConfig) level(xp int) int { return min(10, 1+xp/r.Levelup) }
func (v craftRecipe) odds(level int) (int, int) {
	bonus := max(0, level-v.Level)
	return min(100, v.Success+bonus), min(100, v.Crit+bonus)
}

type ingredient struct {
	name   string
	stock  *int
	need   int
	source string
}

func (c *Content) ingredients(a *store.Achievements, v craftRecipe) []ingredient {
	var out []ingredient
	if i := v.Ore - 1; i >= 0 {
		out = append(out, ingredient{c.Mining.Recipes[i].Name, &a.Mining.Stock[i], v.Ores, "挖矿"})
	}
	if v.Herbs > 0 {
		out = append(out, ingredient{"药草", &a.Garden.Herbs, v.Herbs, "家园"})
	}
	if i := v.Fish - 1; i >= 0 {
		out = append(out, ingredient{c.Fishing.Species[i].Name, &a.Fishing.Stock[i], v.FishQty, "钓鱼"})
	}
	return out
}
func (c *Content) product(v craftRecipe) (string, string) {
	if v.Item == 0 {
		return "鲜鱼药膳", fmt.Sprintf("立即食用 · 技能伤害 +%d%% / %d 秒", c.Farm.Bonus, c.Farm.Seconds*v.Count)
	}
	t := c.Items[v.Item]
	if t.Type == "equip" {
		return t.Name, "随机卓越属性 ×1 · 暴击 ×2"
	}
	return t.Name, fmt.Sprintf("产出 ×%d · 暴击产量翻倍", v.Count)
}

// Reserve room for the best outcome before rolling; a full bag cannot filter out failures.
func (w *World) craft(e *Entity, id int, now time.Time) (string, string) {
	if e.Dead || w.instance || w.trades[e.ID] != nil || petrified(e, now) {
		return "", "当前状态无法打造"
	}
	c := w.content
	for _, v := range c.Craft.Recipes {
		if v.ID != id {
			continue
		}
		level := c.Craft.level(e.ach.CraftXP)
		if level < v.Level {
			return "", "锻造等级不足"
		}
		next := *e
		for _, m := range c.ingredients(&next.ach, v) {
			if *m.stock < m.need {
				return "", m.name + "不足"
			}
			*m.stock -= m.need
		}
		pool := excPool(c.Items[v.Item])
		success, crit := v.odds(level)
		capacity := v.Count
		if pool == nil && crit > 0 {
			capacity *= 2
		}
		if v.Item == 0 {
			if next.ach.Garden.FoodUntil > now.Unix() {
				return "", "料理效果尚未结束"
			}
		} else if !w.fitsIn(bagItems(&next), v.Item, capacity) {
			return "", "请预留暴击产物空间"
		}
		quality, msg := "fail", "打造失败 · 材料已消耗"
		if w.rollIntn(100) < success {
			factor := 1
			quality, msg = "normal", "打造成功"
			if w.rollIntn(100) < crit {
				factor = 2
				quality, msg = "critical", "暴击打造"
			}
			name, _ := c.product(v)
			msg += " · " + name
			count := factor * v.Count
			if v.Item == 0 {
				seconds := count * c.Farm.Seconds
				next.ach.Garden.FoodUntil = now.Unix() + int64(seconds)
				msg += fmt.Sprintf(" %d 秒", seconds)
			} else {
				it := Item{TplID: v.Item, Count: count}
				if pool != nil {
					first := w.rollIntn(len(pool))
					it.Count = 1
					it.Exc = []string{pool[first]}
					if factor == 2 {
						it.Exc = append(it.Exc, pool[(first+1+w.rollIntn(len(pool)-1))%len(pool)])
					}
					msg += fmt.Sprintf(" · 卓越 ×%d", factor)
				} else {
					msg += fmt.Sprintf(" ×%d", count)
				}
				if !w.addItem(&next, it) {
					return "", "背包空间不足"
				}
			}
		}
		next.ach.CraftXP++
		if err := w.persistCraft(&next, now); err != nil {
			return "", "保存失败，请重试"
		}
		*e = next
		return quality, msg
	}
	return "", msgBadPayload
}
func (w *World) onCraft(s *net.Session, f proto.Frame) {
	var q struct {
		Action string
		ID     int
	}
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		c := w.content
		if e == nil || c == nil || c.Craft.Levelup == 0 {
			return
		}
		now := time.Now()
		quality, msg := "", ""
		switch q.Action {
		case "info":
		case "make":
			quality, msg = w.craft(e, q.ID, now)
			if quality == "normal" || quality == "critical" {
				w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
			}
		default:
			msg = msgBadPayload
		}
		level := c.Craft.level(e.ach.CraftXP)
		recipes := []map[string]any{}
		for _, v := range c.Craft.Recipes {
			name, desc := c.product(v)
			success, crit := v.odds(level)
			costs := []map[string]any{}
			for _, m := range c.ingredients(&e.ach, v) {
				costs = append(costs, map[string]any{"name": m.name, "have": *m.stock, "need": m.need, "source": m.source})
			}
			recipes = append(recipes, map[string]any{"id": v.ID, "item": v.Item, "name": name, "desc": desc, "level": v.Level, "success": success, "crit": crit, "costs": costs})
		}
		w.send(e, proto.CmdS2CCraft, f.Seq, map[string]any{"level": level, "progress": e.ach.CraftXP % c.Craft.Levelup, "goal": c.Craft.Levelup, "recipes": recipes, "quality": quality, "msg": msg, "season": w.craftSeasonBoard(e.AccountID, now)})
	})
}
