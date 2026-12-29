package game

import (
	"fmt"
	"time"
)

const eggCap = 99
const essenceCap = 9999

type evolution struct {
	Level int `json:"level"`
	Gems  int `json:"gems"`
}
type SpriteEvo struct {
	Boss, Tower, Seconds, Instant, Price int
	Stages                               []evolution
}

func (c *Content) loadSpriteEvo(path string) error {
	cfg := &c.SpriteEvo
	if err := readYAML(path, cfg); err != nil {
		return err
	}
	if cfg.Boss < 1 || cfg.Boss > 100 || cfg.Tower < 1 || cfg.Tower > 100 || cfg.Seconds < 1 || cfg.Seconds > 86400 || cfg.Instant < 1 || cfg.Instant > 1000000 || cfg.Price < 1 || cfg.Price > essenceCap || len(cfg.Stages) != 3 {
		return fmt.Errorf("spriteevo.yaml: invalid economy or stage count")
	}
	prev := 0
	for _, s := range cfg.Stages {
		if s.Level <= prev || s.Level > spriteCap || s.Gems < 1 || s.Gems > 10 {
			return fmt.Errorf("spriteevo.yaml: invalid stage %+v", s)
		}
		prev = s.Level
	}
	return nil
}
func (w *World) dropEgg(e *Entity, chance int) bool {
	if chance <= 0 || e.sprites.Eggs >= eggCap || w.rollIntn(100) >= chance {
		return false
	}
	e.sprites.Eggs++
	e.dirty = true
	w.sendSprites(e, 0, "获得精灵蛋 ×1")
	return true
}
func (w *World) spriteStage(e *Entity) int {
	if id := w.activeSprite(e); id != 0 {
		return e.sprites.Stages[id-1]
	}
	return 0
}
func (s Sprite) power(e *Entity) int {
	i := s.ID - 1
	extra := e.sprites.Stages[i]*2 + max(0, e.sprites.Quality[i]-1)
	if s.ID == 4 {
		extra /= 2
	}
	return s.bonus(e.sprites.Levels[i]) + extra
}

// One nursery slot. The brood number binds paid and destructive actions to
// the displayed egg, even when two successive rolls have identical results.
func (w *World) nursery(e *Entity, q spriteRequest) string {
	p, c := &e.sprites, w.content.SpriteEvo
	now := time.Now().Unix()
	if q.Action != "buy" && q.Level != p.Brood {
		return "孵化状态已更新"
	}
	switch q.Action {
	case "start":
		if p.Eggs < 1 || p.ReadyAt != 0 || p.Baby != 0 {
			return "缺少精灵蛋或孵化位已满"
		}
		p.Eggs--
		p.Brood++
		p.ReadyAt = now + int64(c.Seconds)
	case "hatch":
		if p.ReadyAt == 0 {
			return "请先放入精灵蛋"
		}
		if now < p.ReadyAt {
			if q.Fee != c.Instant || e.Gold < c.Instant {
				return "孵化中，金币不足或价格已更新"
			}
			e.Gold -= c.Instant
		}
		p.ReadyAt = 0
		p.Baby = w.rollIntn(4) + 1
		p.Grade = w.rollIntn(3) + 1
	case "release", "adopt":
		if p.Baby == 0 || q.ID != p.Baby {
			return "请先孵化"
		}
		i := p.Baby - 1
		if q.Action == "release" {
			gain := p.Grade * 4
			if p.Essence > essenceCap-gain {
				return "精华将溢出，请先兑换"
			}
			p.Essence += gain
		} else {
			if p.Levels[i] > 0 && max(1, p.Quality[i]) >= p.Grade {
				return "已有同等或更高品质"
			}
			p.Levels[i] = max(1, p.Levels[i])
			p.Quality[i] = p.Grade
		}
		p.Baby = 0
		p.Grade = 0
	case "buy":
		if q.Fee != c.Price || p.Essence < c.Price {
			return "精华不足或价格已更新"
		}
		if !w.addItem(e, Item{TplID: tplBless, Count: 1}) {
			return "背包空间不足"
		}
		p.Essence -= c.Price
	default:
		return "无效操作"
	}
	return ""
}
