package game

import (
	"encoding/hex"
	"encoding/json"
	"fmt"
	"os"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

const costumeCap = 3

type Costume struct {
	proto.Appearance `yaml:",inline"`
	Name             string `json:"name"`
	Gold             int    `json:"gold"`
	Achievement      int    `json:"-"`
	Event            string `json:"-"`
	Source           string `json:"source" yaml:"-"`
}

func (c Costume) bit() uint64 { return 1 << (c.ID - 1) }

func (c *Content) loadWardrobe(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	if err := readYAML(path, &c.Wardrobe); err != nil {
		return err
	}
	var seen uint64
	for i := range c.Wardrobe {
		s := &c.Wardrobe[i]
		if s.ID < 1 || s.ID > 64 || seen&s.bit() != 0 || s.Name == "" {
			return fmt.Errorf("invalid wardrobe id/name %d", s.ID)
		}
		seen |= s.bit()
		for _, v := range []string{s.Tint, s.Aura, s.Frame} {
			if _, err := hex.DecodeString(v); len(v) != 6 || err != nil {
				return fmt.Errorf("invalid wardrobe color %q", v)
			}
		}
		switch {
		case s.Gold > 0 && s.Gold <= 10000000 && s.Achievement == 0 && s.Event == "":
			s.Source = fmt.Sprintf("%d 金币", s.Gold)
		case s.Achievement > 0 && s.Gold == 0 && s.Event == "":
			for _, a := range c.Achievements {
				if a.ID == s.Achievement {
					s.Source = "成就 · " + a.Name
				}
			}
		case s.Event == "castle" && s.Gold == 0 && s.Achievement == 0:
			s.Source = "活动 · 通关血色城堡"
		}
		if s.Source == "" {
			return fmt.Errorf("invalid wardrobe source %d", s.ID)
		}
	}
	return nil
}

func (s Costume) ready(e *Entity) bool {
	switch {
	case s.Gold > 0:
		return e.Gold >= s.Gold
	case s.Achievement > 0:
		return e.ach.Unlocked&(1<<(s.Achievement-1)) != 0
	default:
		return s.Event == "castle" && e.ach.CastleWon
	}
}

func (w *World) appearance(e *Entity) *proto.Appearance {
	if w.content != nil && e.ach.Costume != 0 {
		for _, s := range w.content.Wardrobe {
			if s.ID == e.ach.Costume && e.ach.Costumes&s.bit() != 0 {
				return &s.Appearance
			}
		}
	}
	return nil
}

func (w *World) collectionDefense(e *Entity) int {
	n := 0
	if w.content != nil {
		for _, s := range w.content.Wardrobe {
			if e.ach.Costumes&s.bit() != 0 {
				n++
			}
		}
	}
	return min(n, costumeCap)
}

func (w *World) changeWardrobe(e *Entity, action string, id int) string {
	var set Costume
	for _, s := range w.content.Wardrobe {
		if s.ID == id {
			set = s
			break
		}
	}
	if set.ID == 0 && !(action == "equip" && id == 0) {
		return "无效时装"
	}
	next := *e
	switch action {
	case "unlock":
		if e.ach.Costumes&set.bit() != 0 {
			return "已收藏"
		}
		if !set.ready(e) {
			return "尚未满足解锁条件"
		}
		next.Gold -= set.Gold
		next.ach.Costumes |= set.bit()
		w.recompute(&next, false)
	case "equip":
		if id != 0 && e.ach.Costumes&set.bit() == 0 {
			return "尚未解锁"
		}
		if id == e.ach.Costume {
			return ""
		}
		next.ach.Costume = id
	default:
		return "无效操作"
	}
	if err := w.persistBag(&next); err != nil {
		return "保存失败，请重试"
	}
	*e = next
	if action == "equip" {
		w.broadcastTitle(e)
	} else {
		w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
		if set.Gold > 0 {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
	}
	return ""
}

func (w *World) sendWardrobe(e *Entity, seq uint32, msg string) {
	type row struct {
		Costume
		Owned bool `json:"owned"`
		Ready bool `json:"ready"`
	}
	rows := make([]row, 0, len(w.content.Wardrobe))
	for _, s := range w.content.Wardrobe {
		rows = append(rows, row{s, e.ach.Costumes&s.bit() != 0, s.ready(e)})
	}
	w.send(e, proto.CmdS2CWardrobe, seq, map[string]any{"rows": rows, "appearance": w.appearance(e), "gold": e.Gold, "defense": w.collectionDefense(e), "cap": costumeCap, "msg": msg})
}

func (w *World) onWardrobe(s *net.Session, f proto.Frame) {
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
		if q.Action != "info" && q.ID != nil {
			msg = w.changeWardrobe(e, q.Action, *q.ID)
		}
		w.sendWardrobe(e, f.Seq, msg)
	})
}
