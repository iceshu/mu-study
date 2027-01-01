package game

import "fmt"

type PetConfig struct {
	Names   []string `json:"names"`
	Chance  int      `json:"chance"`
	Cap     int      `json:"cap"`
	Feed    int      `json:"feed"`
	Defense int      `json:"defense"`
	Step    int      `json:"step"`
}

func (c *Content) loadPets(path string) error {
	var p PetConfig
	if err := readYAML(path, &p); err != nil {
		return err
	}
	if len(p.Names) != 4 || p.Chance < 1 || p.Chance > 100 || p.Cap < 2 || p.Cap > 50 || p.Feed < 1 || p.Feed > 100000 || p.Defense < 1 || p.Defense > 10 || p.Step < 1 || p.Step >= p.Cap {
		return fmt.Errorf("pet.yaml: invalid collection rules")
	}
	seen := map[string]bool{}
	for _, name := range p.Names {
		if name == "" || len([]rune(name)) > 4 || seen[name] {
			return fmt.Errorf("pet.yaml: invalid name %q", name)
		}
		seen[name] = true
	}
	c.Pets = p
	return nil
}

func (w *World) dropPetEgg(e *Entity) {
	p := &e.sprites.Pets
	chance := w.content.Pets.Chance
	if chance <= 0 || p.Eggs >= eggCap || w.rollIntn(100) >= chance {
		return
	}
	p.Eggs++
	e.dirty = true
	w.sendSprites(e, 0, "获得宠物蛋 ×1")
}

func (w *World) petDefense(e *Entity) int {
	if w.content == nil {
		return 0
	}
	c := w.content.Pets
	total := 0
	for _, lv := range e.sprites.Pets.Levels {
		if lv > 0 && c.Step > 0 {
			total += c.Defense + (min(lv, c.Cap)-1)/c.Step
		}
	}
	return total
}

func (w *World) petState(e *Entity) map[string]any {
	return map[string]any{"growth": e.petGrowth(), "gold": e.Gold, "rules": w.content.Pets, "collection": e.sprites.Pets, "bonus": w.petDefense(e)}
}

// Mutate only the sprite transaction's copy; level binds paid requests to the displayed price.
func (w *World) petAction(e *Entity, q spriteRequest) string {
	p, c := &e.sprites.Pets, w.content.Pets
	if q.ID < 1 || q.ID > len(c.Names) {
		return "无效宠物"
	}
	lv := &p.Levels[q.ID-1]
	switch q.Action {
	case "pet_hatch":
		if *lv != 0 || p.Eggs < 1 {
			return "已收藏或缺少宠物蛋"
		}
		p.Eggs--
		*lv = 1
	case "pet_feed", "pet_feed_gate":
		if *lv < 1 || *lv >= c.Cap || *lv != q.Level {
			return "不可喂养或等级已更新"
		}
		target := *lv + 1
		if q.Action == "pet_feed_gate" {
			target = c.Cap
			for _, gate := range e.petGrowth().Gates {
				if gate > *lv {
					target = min(gate, c.Cap)
					break
				}
			}
		}
		cost := 0
		for level := *lv; level < target; level++ {
			cost += c.Feed * level
		}
		if q.Fee != cost || e.Gold < cost {
			return "金币不足或价格已更新"
		}
		e.Gold -= cost
		*lv = target
	case "pet_follow":
		if e.away(q.ID) {
			return "请先领取宠物远征奖励"
		}
		if *lv < 1 {
			return "请先孵化"
		}
		p.Active = q.ID
	case "pet_rest":
		if p.Active != q.ID {
			return "跟随状态已更新"
		}
		p.Active = 0
	default:
		return "无效操作"
	}
	return ""
}
