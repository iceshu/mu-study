package game

import (
	"encoding/hex"
	"fmt"
	"os"

	"mirserver/internal/proto"
)

type MountSkin struct {
	ID      int    `json:"id"`
	Name    string `json:"name"`
	Tint    string `json:"tint"`
	Gold    int    `json:"gold"`
	Defense int    `json:"defense"`
}

func (c *Content) loadMountSkins(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	if err := readYAML(path, &c.MountSkins); err != nil {
		return err
	}
	if len(c.MountSkins) < 1 || len(c.MountSkins) > 4 {
		return fmt.Errorf("mountskin.yaml: expected 1–4 dyes")
	}
	seen := map[int]bool{}
	for _, s := range c.MountSkins {
		_, err := hex.DecodeString(s.Tint)
		if s.ID < 1 || s.ID > 64 || seen[s.ID] || s.Name == "" || len([]rune(s.Name)) > 8 || len(s.Tint) != 6 || err != nil || s.Gold < 1 || s.Gold > 99999999 || s.Defense < 1 || s.Defense > 10 {
			return fmt.Errorf("mountskin.yaml: invalid dye %d", s.ID)
		}
		seen[s.ID] = true
	}
	return nil
}
func (s MountSkin) owned(e *Entity) bool { return e.mounts.Skins&(1<<(s.ID-1)) != 0 }
func (w *World) skinDefense(e *Entity) int {
	if w.content == nil {
		return 0
	}
	n := 0
	for _, s := range w.content.MountSkins {
		if s.owned(e) {
			n += s.Defense
		}
	}
	return n
}
func (w *World) mountTint(e *Entity) string {
	if w.content != nil && e.riding != 0 {
		for _, s := range w.content.MountSkins {
			if s.ID == e.mounts.Dye && s.owned(e) {
				return s.Tint
			}
		}
	}
	return ""
}

type skinRow struct {
	MountSkin
	Owned bool `json:"owned"`
}

func (w *World) skinRows(e *Entity) []skinRow {
	rows := make([]skinRow, 0, len(w.content.MountSkins))
	for _, s := range w.content.MountSkins {
		rows = append(rows, skinRow{s, s.owned(e)})
	}
	return rows
}
func (w *World) skinAction(e *Entity, action string, id, fee int) string {
	var skin MountSkin
	for _, s := range w.content.MountSkins {
		if s.ID == id {
			skin = s
			break
		}
	}
	if skin.ID == 0 && !(action == "skin_equip" && id == 0) {
		return "无效染色"
	}
	next := *e
	if action == "skin_unlock" {
		if skin.owned(e) {
			return "已收藏"
		}
		if fee != skin.Gold {
			return "价格已更新"
		}
		if e.Gold < skin.Gold {
			return "金币不足"
		}
		next.Gold -= skin.Gold
		next.mounts.Skins |= 1 << (id - 1)
		w.recompute(&next, false)
	} else {
		if id != 0 && !skin.owned(e) {
			return "尚未收藏"
		}
		if id == e.mounts.Dye {
			return ""
		}
		next.mounts.Dye = id
	}
	if err := w.persistBag(&next); err != nil {
		return "保存失败，请重试"
	}
	*e = next
	if action == "skin_unlock" {
		w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	} else if e.riding != 0 {
		w.syncRide(e)
	}
	return ""
}
