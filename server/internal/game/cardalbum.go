package game

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type cardSet struct {
	Name    string `json:"name"`
	IDs     []int  `json:"ids"`
	Defense int    `json:"defense"`
}
type cardAlbumConfig struct {
	Chance int       `json:"chance"`
	Costs  []int     `json:"costs"`
	HP     int       `yaml:"hp_per_star" json:"hpPerStar"`
	Sets   []cardSet `json:"sets"`
	names  map[int]string
}

func (c *Content) loadCardAlbum(dir string) error {
	path := filepath.Join(dir, "cardalbum.yaml")
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	a := &c.Codex.album
	if err := readYAML(path, a); err != nil {
		return err
	}
	if a.Chance < 1 || a.Chance > 100 || len(a.Costs) != 3 || a.Costs[0] != 1 || a.Costs[1] < 2 || a.Costs[2] < a.Costs[1] || a.Costs[2] > 99 || a.HP < 1 || a.HP > 5 || len(a.Sets) < 1 || len(a.Sets) > 6 {
		return fmt.Errorf("cardalbum: invalid drop, tiers or set count")
	}
	a.names = make(map[int]string)
	for _, s := range a.Sets {
		if s.Name == "" || len(s.IDs) != 3 || s.Defense < 1 || s.Defense > 5 {
			return fmt.Errorf("cardalbum: invalid set %q", s.Name)
		}
		for _, id := range s.IDs {
			m := c.Monsters[id]
			if id < 1 || m.Name == "" || m.Static || a.names[id] != "" {
				return fmt.Errorf("cardalbum: invalid or repeated monster %d", id)
			}
			a.names[id] = m.Name
		}
	}
	return nil
}

func (w *World) dropCard(e *Entity, id int) {
	a := &w.content.Codex.album
	card := e.codex.Cards[id]
	if a.names[id] == "" || card.Stars >= len(a.Costs) || card.Stars < 0 {
		return
	}
	// Stop rolling once the remaining upgrades are fully funded.
	need := 0
	for _, cost := range a.Costs[card.Stars:] {
		need += cost
	}
	if card.Copies >= need || w.rollIntn(100) >= a.Chance {
		return
	}
	if e.codex.Cards == nil {
		e.codex.Cards = make(map[int]store.MonsterCard)
	}
	card.Copies++
	e.codex.Cards[id] = card
	e.dirty = true
	w.send(e, proto.CmdS2CSysNotice, 0, proto.SysNotice{Kind: "event", Text: "获得怪物卡 · " + a.names[id] + " ×1"})
}

type cardBonus struct {
	HP  int `json:"hp"`
	Def int `json:"def"`
}

func (w *World) albumBonus(e *Entity) (b cardBonus) {
	if w.content == nil || len(e.codex.Cards) == 0 {
		return
	}
	a := &w.content.Codex.album
	for _, s := range a.Sets {
		full := true
		for _, id := range s.IDs {
			n := e.codex.Cards[id].Stars
			if n < 1 || n > len(a.Costs) {
				full = false
				continue
			}
			b.HP += n * a.HP
		}
		if full {
			b.Def += s.Defense
		}
	}
	return
}
func (w *World) albumState(e *Entity) map[string]any {
	a := &w.content.Codex.album
	if len(a.Sets) == 0 {
		return nil
	}
	cards := make(map[int]store.MonsterCard, len(a.names))
	for id := range a.names {
		cards[id] = e.codex.Cards[id]
	}
	return map[string]any{"rules": a, "names": a.names, "cards": cards, "bonus": w.albumBonus(e)}
}
func (w *World) bindCard(e *Entity, id, target int) (bool, string) {
	a := &w.content.Codex.album
	card := e.codex.Cards[id]
	if e.Dead {
		return false, "死亡时无法操作卡牌"
	}
	if a.names[id] == "" || target < 1 || target > len(a.Costs) || card.Stars != target-1 {
		return false, "卡牌或星级已变化"
	}
	cost := a.Costs[target-1]
	if card.Copies < cost {
		return false, "同名卡不足"
	}
	next := *e
	next.codex = e.codex.Snapshot()
	card.Copies -= cost
	card.Stars = target
	next.codex.Cards[id] = card
	w.recompute(&next, false)
	if err := w.persistBag(&next); err != nil {
		return false, "保存失败，请重试"
	}
	*e = next
	if target == 1 {
		return true, "卡牌收录成功"
	}
	return true, "卡牌融合成功"
}

func (w *World) onCardAlbum(s *net.Session, f proto.Frame) {
	var req struct{ ID, Target int }
	err := json.Unmarshal(f.Payload, &req)
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil || w.content == nil || w.content.Codex.Size == 0 {
			return
		}
		ok, msg := false, "无效卡牌请求"
		if err == nil {
			ok, msg = w.bindCard(e, req.ID, req.Target)
		}
		if ok {
			w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
		}
		state := w.codexState(e)
		state["msg"] = msg
		w.send(e, proto.CmdS2CCodex, f.Seq, state)
	})
}
