package game

import (
	"fmt"
	"os"

	"mirserver/internal/proto"
)

const maxStar = 10

type AdvanceRule struct {
	Material    int  `json:"material"`
	Count       int  `json:"count"`
	Gold        int  `json:"gold"`
	Rate        int  `json:"rate"`
	Decay       int  `json:"-"`
	Pity        int  `json:"pity"`
	FailConsume bool `yaml:"fail_consume" json:"failConsume"`
}

func (r AdvanceRule) valid(c *Content) bool {
	return c.Items[r.Material].Type == "jewel" && r.Count > 0 && r.Count <= 99 &&
		r.Gold > 0 && r.Gold <= 100000000 && r.Rate > 0 && r.Rate <= 100 &&
		r.Decay >= 0 && r.Decay <= (r.Rate-1)/(maxStar-1) && r.Pity >= 1 && r.Pity <= 100
}
func (c *Content) loadWings(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	if err := readYAML(path, &c.WingRecipe); err != nil {
		return err
	}
	if !c.WingRecipe.valid(c) {
		return fmt.Errorf("invalid wings.yaml")
	}
	return nil
}
func (e *Entity) mountStar(id int) int {
	if id < 1 || id > 4 {
		return 0
	}
	return min(maxStar, max(0, e.mounts.Stars[id-1]))
}
func (m Mount) scaled(e *Entity) Mount {
	star := e.mountStar(m.ID)
	m.Speed += star
	m.Defense += star
	return m
}

type advanceQuote struct {
	AdvanceRule
	Failures int    `json:"failures"`
	Name     string `json:"name"`
	Have     int    `json:"have"`
}

func (w *World) quote(e *Entity, r AdvanceRule, star, failures int) advanceQuote {
	r.Count *= star + 1
	r.Gold *= star + 1
	r.Rate -= r.Decay * star
	if failures+1 >= r.Pity {
		r.Rate = 100
	}
	return advanceQuote{r, failures, w.content.Items[r.Material].Name, bagCount(e, r.Material)}
}
func (w *World) wingState(e *Entity) any {
	cl := w.content.Classes[e.Class]
	base, out := w.content.Items[cl.Wings], w.content.Items[cl.Wings2]
	if base.TplID == 0 || out.TplID == 0 || w.content.WingRecipe.Material == 0 {
		return nil
	}
	return map[string]any{"base": base.TplID, "from": base.Name, "to": out.Name, "def": out.Def, "damage": out.DmgUp, "absorb": out.Absorb, "recipe": w.quote(e, w.content.WingRecipe, 0, e.mounts.WingFailures)}
}

// ID is the mount ID or the explicitly selected bag slot. Work on a value
// copy (including bag and counters) so failed saves never apply partial costs.
func (w *World) advance(e *Entity, wing bool, id, fee int) string {
	next := *e
	var q advanceQuote
	var failures *int
	cl := w.content.Classes[e.Class]
	if wing {
		if w.content.WingRecipe.Material == 0 || cl.Wings == 0 || cl.Wings2 == 0 || id < 0 || id >= bagCapacity(e) || e.Inv[id].TplID != cl.Wings || e.Inv[id].Count != 1 {
			return "请选择背包中的本职业一代翅膀"
		}
		failures = &next.mounts.WingFailures
		q = w.quote(e, w.content.WingRecipe, 0, *failures)
	} else {
		if id < 1 || id > len(w.content.Mounts) || !w.content.Mounts[id-1].owned(e) {
			return "尚未解锁"
		}
		star := e.mountStar(id)
		if star >= maxStar {
			return "已满星"
		}
		failures = &next.mounts.Failures[id-1]
		q = w.quote(e, w.content.Mounts[id-1].Advance, star, *failures)
	}
	if fee != q.Gold {
		return "价格已更新"
	}
	if e.Gold < fee || q.Have < q.Count {
		return "材料或金币不足"
	}
	ok := w.rollIntn(100) < q.Rate
	next.Gold -= fee
	if ok || q.FailConsume {
		for range q.Count {
			if !consumeOne(&next, q.Material) {
				return "材料不足"
			}
		}
	}
	msg := "失败 · 保底进度增加"
	if ok {
		*failures = 0
		if wing {
			next.Inv[id].TplID = cl.Wings2
			msg = "合成成功 · " + w.content.Items[cl.Wings2].Name
		} else {
			next.mounts.Stars[id-1] = e.mountStar(id) + 1
			w.recompute(&next, false)
			msg = fmt.Sprintf("进阶成功 · %d 星", next.mountStar(id))
		}
	} else {
		(*failures)++
	}
	if err := w.persistBag(&next); err != nil {
		return "保存失败，请重试"
	}
	*e = next
	if ok && !wing && e.riding == id {
		w.syncRide(e)
	}
	w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
	w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	return msg
}
