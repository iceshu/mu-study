package game

import (
	"fmt"
	"time"
)

type PetConfig struct {
	Attack   []int    `json:"attack"`
	Heal     []int    `json:"heal"`
	Cooldown int      `json:"cooldown"`
	Names    []string `json:"names"`
	Chance   int      `json:"chance"`
	Cap      int      `json:"cap"`
	Feed     int      `json:"feed"`
	Defense  int      `json:"defense"`
	Step     int      `json:"step"`
}

func (c *Content) loadPets(path string) error {
	var p PetConfig
	if err := readYAML(path, &p); err != nil {
		return err
	}
	if len(p.Names) != 4 || p.Chance < 1 || p.Chance > 100 || p.Cap < 2 || p.Cap > 50 || p.Feed < 1 || p.Feed > 100000 || p.Defense < 1 || p.Defense > 10 || p.Step < 1 || p.Step >= p.Cap {
		return fmt.Errorf("pet.yaml: invalid collection rules")
	}
	if len(p.Attack) != 4 || len(p.Heal) != 4 || p.Cooldown < 1 || p.Cooldown > 300 {
		return fmt.Errorf("pet.yaml: invalid evolution rules")
	}
	for i, atk := range p.Attack {
		if atk < 0 || atk > 100 || p.Heal[i] < 1 || p.Heal[i] > 100 || i > 0 && (atk <= p.Attack[i-1] || p.Heal[i] < p.Heal[i-1]) {
			return fmt.Errorf("pet.yaml: invalid stage %d", i)
		}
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

// One nearest eligible drop per follower per scan. Use the normal automatic
// pickup path for party distribution, capacity checks, rewards and despawn.
func (w *World) tickPetLoot(now time.Time) {
	if len(w.drops) == 0 || now.Before(w.nextPetLoot) {
		return
	}
	w.nextPetLoot = now.Add(500 * time.Millisecond)
	for _, e := range w.entities {
		if !e.sprites.Pets.AutoLoot || e.Kind != "player" || e.sess == nil || w.bySession[e.sess.ID()] != e.ID || e.Dead || e.HP <= 0 || petrified(e, now) || w.trades[e.ID] != nil {
			continue
		}
		if _, _, heal := w.petPower(e); heal == 0 {
			continue
		}
		radius := pickupRange + w.spriteBonus(e, 4)
		var best int64
		distance := 0
		for id, d := range w.drops {
			if d == nil || d.roll != nil || !now.Before(d.Expire) {
				continue
			}
			dist := chebyshevXY(e.X, e.Y, d.X, d.Y)
			if best != 0 && (dist > distance || dist == distance && id >= best) {
				continue
			}
			if dist > radius+w.reachBonus(d) || !w.lootAllowed(e, d) || !w.autoPickupFits(e, d) {
				continue
			}
			best, distance = id, dist
		}
		if best != 0 {
			w.handlePickUp(e.sess, 0, best, true)
		}
	}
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
	p := e.sprites.Pets
	if id := p.Active; id > 0 && id <= len(p.Levels) && p.Levels[id-1] > 0 && !e.away(id) && p.Skills[id-1] == petShell {
		total += 6
	}
	return total
}

// Derive the stage instead of storing a second, potentially stale level track.
func (w *World) petPower(e *Entity) (stage, attack, heal int) {
	p := e.sprites.Pets
	if w.content == nil || p.Active < 1 || p.Active > len(p.Levels) || e.away(p.Active) {
		return
	}
	lv, c := p.Levels[p.Active-1], w.content.Pets
	if lv < 1 || lv > c.Cap || len(c.Attack) != 4 || len(c.Heal) != 4 {
		return
	}
	for _, gate := range e.petGrowth().Gates {
		if lv >= gate {
			stage++
		}
	}
	attack, heal = c.Attack[stage]+2*p.Lineage[p.Active-1], c.Heal[stage]
	switch p.Skills[p.Active-1] {
	case petFang:
		attack += 6
	case petSpring:
		heal = min(100, heal+8)
	}
	return stage, attack, heal
}

func (w *World) petState(e *Entity, now time.Time) map[string]any {
	stage, attack, heal := w.petPower(e)
	return map[string]any{"growth": e.petGrowth(), "gold": e.Gold, "rules": w.content.Pets, "collection": e.sprites.Pets, "bonus": w.petDefense(e),
		"training": w.petTrainingState(e, now), "stage": stage, "attack": attack, "heal": heal, "serverNowMs": now.UnixMilli()}
}

// Mutate only the sprite transaction's copy; level binds paid requests to the displayed price.
func (w *World) petAction(e *Entity, q spriteRequest, now time.Time) string {
	p, c := &e.sprites.Pets, w.content.Pets
	if q.ID < 1 || q.ID > len(c.Names) || q.ID > len(p.Levels) {
		return "无效宠物"
	}
	lv := &p.Levels[q.ID-1]
	switch q.Action {
	case "pet_heal", "pet_loot_on", "pet_loot_off":
		_, _, heal := w.petPower(e)
		if p.Active != q.ID || heal == 0 || petrified(e, now) {
			return "需要可行动的跟随宠物"
		}
		if q.Action != "pet_heal" {
			p.AutoLoot = q.Action == "pet_loot_on"
			break
		}
		if now.UnixMilli() < p.HealReadyAt {
			return "宠物治疗冷却中"
		}
		if e.HP >= e.MaxHP {
			return "生命已满"
		}
		e.HP = min(e.MaxHP, e.HP+max(1, e.MaxHP*heal/100))
		p.HealReadyAt = now.Add(time.Duration(c.Cooldown) * time.Second).UnixMilli()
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
