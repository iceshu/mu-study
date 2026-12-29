package game

import (
	"encoding/json"
	"fmt"
	"os"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

const spriteCap = 20

type Sprite struct {
	ID          int    `json:"id"`
	Name        string `json:"name"`
	Gate        string `json:"gate"`
	Goal        int    `json:"goal"`
	Gold        int    `json:"gold"`
	Gems        int    `json:"gems"`
	Base        int    `json:"-"`
	Step        int    `json:"-"`
	Requirement string `yaml:"-" json:"requirement"`
}

func (c *Content) loadSprites(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	if err := readYAML(path, &c.Sprites); err != nil {
		return err
	}
	if len(c.Sprites) != 4 || c.Items[tplBless].Name == "" {
		return fmt.Errorf("sprites.yaml: need four tiers and bless jewel")
	}
	for i := range c.Sprites {
		s := &c.Sprites[i]
		s.Requirement = c.unlockRequirement(s.Gate, s.Goal)
		if s.ID != i+1 || s.Name == "" || s.Requirement == "" || s.Goal < 1 || s.Gold < 1 || s.Gold > 1000000 || s.Gems < 1 || s.Gems > 10 || s.Base < 1 || s.Base > 50 || s.Step < 1 || s.Step >= spriteCap || s.ID == 4 && s.bonus(spriteCap) > 6 {
			return fmt.Errorf("sprites.yaml: invalid tier %d", i+1)
		}
	}
	return nil
}
func (s Sprite) bonus(level int) int { return s.Base + (max(1, level)-1)/s.Step }
func (w *World) activeSprite(e *Entity) int {
	id := e.sprites.Active
	if w.content != nil && id > 0 && id <= len(w.content.Sprites) {
		if lv := e.sprites.Levels[id-1]; lv > 0 && lv <= spriteCap {
			return id
		}
	}
	return 0
}
func (w *World) spriteBonus(e *Entity, id int) int {
	if w.activeSprite(e) != id {
		return 0
	}
	return w.content.Sprites[id-1].bonus(e.sprites.Levels[id-1])
}

type spriteRequest struct {
	Action         string
	ID, Fee, Level int
}

func (w *World) spriteAction(e *Entity, q spriteRequest) string {
	if q.Action == "info" {
		return ""
	}
	if e.Dead || e.HP <= 0 || w.trades[e.ID] != nil {
		return "当前状态不可操作"
	}
	if q.ID < 1 || q.ID > len(w.content.Sprites) {
		return "无效精灵"
	}
	i := q.ID - 1
	s := w.content.Sprites[i]
	lv := e.sprites.Levels[i]
	next := *e
	switch q.Action {
	case "unlock":
		if lv != 0 || !meetsGate(e, s.Gate, s.Goal) {
			return "已拥有或未满足条件"
		}
		if s.Gate == "gold" {
			if q.Fee != s.Goal {
				return "价格已更新"
			}
			next.Gold -= s.Goal
		}
		next.sprites.Levels[i] = 1
	case "activate":
		if lv < 1 || lv > spriteCap {
			return "尚未解锁"
		}
		if e.sprites.Active == q.ID {
			return ""
		}
		next.sprites.Active = q.ID
	case "gold", "gems":
		if lv < 1 || lv >= spriteCap || q.Level != lv {
			return "不可喂养或等级已更新"
		}
		if q.Action == "gold" {
			cost := s.Gold * lv
			if q.Fee != cost || next.Gold < cost {
				return "金币不足或价格已更新"
			}
			next.Gold -= cost
		} else {
			if q.Fee != s.Gems {
				return "价格已更新"
			}
			for j := 0; j < s.Gems; j++ {
				if !consumeOne(&next, tplBless) {
					return "祝福宝石不足"
				}
			}
		}
		next.sprites.Levels[i]++
	default:
		return "无效操作"
	}
	w.recompute(&next, false)
	if err := w.persistBag(&next); err != nil {
		return "保存失败，请重试"
	}
	*e = next
	if q.Action == "activate" {
		for _, other := range w.othersNear(e.X, e.Y, e.ID) {
			w.sendID(other, proto.CmdS2CSpriteChange, 0, map[string]any{"id": e.ID, "sprite": q.ID})
		}
	}
	w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
	w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	return ""
}
func (w *World) onSprite(sess *net.Session, f proto.Frame) {
	var q spriteRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		if e := w.playerOf(sess); e != nil && w.content != nil {
			w.sendSprites(e, f.Seq, w.spriteAction(e, q))
		}
	})
}
func (w *World) sendSprites(e *Entity, seq uint32, msg string) {
	if w.content == nil || len(w.content.Sprites) == 0 {
		return
	}
	type row struct {
		Sprite
		Level int  `json:"level"`
		Bonus int  `json:"bonus"`
		Ready bool `json:"ready"`
	}
	rows := make([]row, 0, 4)
	for i, s := range w.content.Sprites {
		lv := e.sprites.Levels[i]
		s.Gold *= lv
		rows = append(rows, row{s, lv, s.bonus(lv), meetsGate(e, s.Gate, s.Goal)})
	}
	w.send(e, proto.CmdS2CSpriteState, seq, map[string]any{"rows": rows, "active": w.activeSprite(e), "radius": pickupRange + w.spriteBonus(e, 4), "msg": msg, "cap": spriteCap})
}
