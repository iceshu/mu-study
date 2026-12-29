package game

import (
	"fmt"
	"os"
	"regexp"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type TameConfig struct {
	Interval, Lifetime, Capacity, Daily, Material int
	Sites                                         map[string]struct {
		Name string
		X, Y int
	}
}

func (c *Content) loadTame(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	t := &c.Tame
	if err := readYAML(path, t); err != nil {
		return err
	}
	if t.Interval < t.Lifetime || t.Interval > 86400 || t.Lifetime < 10 || t.Capacity < 1 || t.Capacity > len(store.Mounts{}.Stable) || t.Daily < 1 || t.Daily > 100 || len(t.Sites) == 0 || len(c.Mounts) != 4 || c.Monsters[4].HP < 2 || c.Items[t.Material].Type != "jewel" {
		return fmt.Errorf("invalid tame.yaml")
	}
	for id, s := range t.Sites {
		if id == "" || s.Name == "" || s.X < 0 || s.Y < 0 {
			return fmt.Errorf("invalid tame site %q", id)
		}
	}
	return nil
}
func (w *World) tickTame(now time.Time) {
	if w.instance || w.content == nil {
		return
	}
	t := w.content.Tame
	site, ok := t.Sites[w.mapID]
	if !ok {
		return
	}
	if w.wild != nil && !now.Before(w.wild.guardianUntil) {
		w.despawnMonsterQuiet(w.wild)
		w.wild = nil
	}
	if now.Before(w.nextWild) || w.wild != nil {
		return
	}
	w.nextWild = now.Add(time.Duration(t.Interval) * time.Second)
	if !w.IsWalkable(site.X, site.Y) || w.inSafeZone(site.X, site.Y) {
		return
	}
	skin := 1 + w.rollIntn(4)
	tpl := w.content.Monsters[4]
	hp := tpl.HP * skin
	m := &Entity{ID: w.allocID(), Kind: "monster", Name: "野生·" + w.content.Mounts[skin-1].Name, TplID: 4, X: site.X, Y: site.Y, HomeX: site.X, HomeY: site.Y, HP: hp, MaxHP: hp, SpawnIdx: -1, wildSkin: skin, guardianUntil: now.Add(time.Duration(t.Lifetime) * time.Second)}
	w.wild = m
	w.entities[m.ID] = m
	w.grid.Add(m.ID, m.X, m.Y)
	w.broadcastSpawn(m)
	if w.realm != nil {
		w.realm.Announce(fmt.Sprintf("%s 出现在%s (%d,%d)，%d 秒后离开！削弱至 30%% 后用%s捕捉。", m.Name, site.Name, m.X, m.Y, t.Lifetime, w.content.Items[t.Material].Name), "event")
	}
}
func tameChance(hp, total, skin int) int {
	if hp <= 0 || total <= 0 || hp*100 > total*30 || skin < 1 || skin > 4 {
		return 0
	}
	return min(95, max(5, 100-2*(hp*100/total)-10*(skin-1)))
}
func (e *Entity) captured(id int) *store.Capture {
	if id > 0 {
		for i := range e.mounts.Stable {
			if e.mounts.Stable[i].ID == id {
				return &e.mounts.Stable[i]
			}
		}
	}
	return nil
}
func (e *Entity) capturesToday(now time.Time) int {
	if e.mounts.CaptureDay == dailyDate(now) {
		return e.mounts.DailyCaptures
	}
	return 0
}
func (w *World) stableState(e *Entity) any {
	t := w.content.Tame
	list := []store.Capture{}
	for _, c := range e.mounts.Stable {
		if c.ID > 0 {
			list = append(list, c)
		}
	}
	return map[string]any{"list": list, "active": e.mounts.ActiveCapture, "capacity": t.Capacity, "daily": t.Daily, "used": e.capturesToday(time.Now()), "item": w.content.Items[t.Material].Name, "have": bagCount(e, t.Material)}
}

var tameName = regexp.MustCompile(`^[\p{Han}a-zA-Z0-9]{1,8}$`)

func (w *World) tameAction(e *Entity, action string, id int, name string, now time.Time) string {
	t := w.content.Tame
	if t.Capacity == 0 || e.Dead || e.HP <= 0 || w.trades[e.ID] != nil {
		return "当前状态不可操作"
	}
	next := *e
	s := &next.mounts
	msg := ""
	caught := false
	switch action {
	case "capture":
		m := w.wild
		if m == nil || m.ID != int64(id) || m.Dead || !now.Before(m.guardianUntil) || w.entities[m.ID] != m || chebyshevXY(e.X, e.Y, m.X, m.Y) > 3 {
			return "请靠近野生坐骑"
		}
		chance := tameChance(m.HP, m.MaxHP, m.wildSkin)
		if chance == 0 {
			return "请先削弱至 30% 生命"
		}
		used := e.capturesToday(now)
		if used >= t.Daily {
			return "今日捕捉已达上限"
		}
		slot := -1
		count := 0
		for i, c := range s.Stable {
			if c.ID != 0 {
				count++
			} else if slot < 0 {
				slot = i
			}
		}
		if count >= t.Capacity {
			return "马厩已满"
		}
		if !consumeOne(&next, t.Material) {
			return "缺少" + w.content.Items[t.Material].Name
		}
		msg = "捕捉失败，已消耗" + w.content.Items[t.Material].Name
		if w.rollIntn(100) < chance {
			caught = true
			s.LastCapture++
			s.CaptureDay = dailyDate(now)
			s.DailyCaptures = used + 1
			skin := m.wildSkin
			s.Stable[slot] = store.Capture{ID: s.LastCapture, Skin: skin, Name: w.content.Mounts[skin-1].Name, Speed: skin*6 + 1 + w.rollIntn(6), Defense: skin + w.rollIntn(3)}
			msg = "捕捉成功，已送入马厩"
		}
	case "rename", "release", "saddle":
		c := next.captured(id)
		if c == nil {
			return "未找到坐骑"
		}
		switch action {
		case "rename":
			if !tameName.MatchString(name) {
				return "限 1–8 个汉字、字母或数字"
			}
			c.Name = name
		case "release":
			if s.ActiveCapture == id {
				return "请先卸下坐骑"
			}
			*c = store.Capture{}
		case "saddle":
			s.Equipped = 0
			if s.ActiveCapture == id {
				s.ActiveCapture = 0
			} else {
				s.ActiveCapture = id
			}
			w.recompute(&next, false)
		}
	default:
		return "无效操作"
	}
	if err := w.persistBag(&next); err != nil {
		return "保存失败，请重试"
	}
	*e = next
	if caught {
		w.despawnMonsterQuiet(w.wild)
		w.wild = nil
	}
	if action == "saddle" {
		w.ride(e, 0)
		w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
	}
	if action == "capture" {
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	}
	return msg
}
