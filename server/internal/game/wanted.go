package game

import (
	"context"
	"encoding/json"
	"fmt"
	"os"
	"sort"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type wantedConfig struct{ Step, Cap int }

func (c *Content) loadWanted(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var v wantedConfig
	if err := readYAML(path, &v); err != nil {
		return err
	}
	if v.Step < 1 || v.Cap < v.Step || v.Cap > 100000000 || v.Cap%v.Step != 0 {
		return fmt.Errorf("wanted.yaml: cap must be a positive multiple of step up to 100000000")
	}
	c.Wanted = v
	return nil
}

type wantedRequest struct {
	Action      string
	Target, Rev int64
	Step, Page  int
}

type wantedStore interface {
	SaveWanted(context.Context, store.PlayerData, store.PlayerData) error
}

// Only the owning world can move gold between a purse and a poster. Stage
// both snapshots so failed commits cannot leak a charge or duplicate a claim.
func (w *World) moveWanted(p, target *Entity, gain int) bool {
	gold, ok := addGold(p.Gold, max(gain, 0))
	if !ok || gold < -gain || target.wantedGold < gain {
		return false
	}
	gold += min(gain, 0)
	if w.players != nil {
		db, ok := w.players.(wantedStore)
		if !ok {
			return false
		}
		a, b := w.snapshotPlayer(p), w.snapshotPlayer(target)
		a.Gold = gold
		b.WantedGold -= gain
		b.WantedRev++
		if err := db.SaveWanted(context.Background(), a, b); err != nil {
			return false
		}
	}
	p.Gold = gold
	target.wantedGold -= gain
	target.wantedRev++
	p.dirty, target.dirty = true, true
	w.send(p, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(p))
	return true
}

func (w *World) claimWanted(hunter, target *Entity) {
	if w.instance || w.content == nil || w.content.Wanted.Step == 0 || target.wantedGold <= 0 || hunter == target || hunter.AccountID == target.AccountID {
		return
	}
	gold := target.wantedGold
	msg := "通缉结算失败，赏金仍保留"
	if w.moveWanted(hunter, target, gold) {
		msg = fmt.Sprintf("通缉令 · 击杀「%s」，领取 %d 金币", target.Name, gold)
	}
	w.send(hunter, proto.CmdS2CSysNotice, 0, proto.SysNotice{Text: msg, Kind: "system"})
}

func listedWanted(e *Entity) bool {
	return e != nil && e.Kind == "player" && !e.Dead && e.PKCount >= pkMurderer
}

func (w *World) fundWanted(e *Entity, q wantedRequest) string {
	t, c := w.entities[q.Target], w.content.Wanted
	switch {
	case c.Step == 0 || w.instance || e.Dead || w.trades[e.ID] != nil:
		return "当前无法加赏"
	case !listedWanted(t) || t == e || e.AccountID == t.AccountID:
		return "目标已下榜或不可加赏"
	case q.Rev != t.wantedRev || q.Step != c.Step:
		return "赏金已变化，请重新确认"
	case t.wantedGold > c.Cap-c.Step:
		return "赏池已满"
	case e.Gold < c.Step:
		return "金币不足"
	case !w.moveWanted(e, t, -c.Step):
		return "保存失败，请重试"
	}
	return fmt.Sprintf("已为「%s」加赏 %d 金币", t.Name, c.Step)
}

func (w *World) wanted(e *Entity, q wantedRequest) map[string]any {
	c := w.content.Wanted
	msg := ""
	var targets []*Entity
	if c.Step == 0 || w.instance {
		msg = "当前地图未开放通缉令"
	} else {
		switch q.Action {
		case "info":
		case "fund":
			msg = w.fundWanted(e, q)
		default:
			msg = msgBadPayload
		}
		for _, t := range w.entities {
			if listedWanted(t) {
				targets = append(targets, t)
			}
		}
	}
	sort.Slice(targets, func(i, j int) bool {
		a, b := targets[i], targets[j]
		if a.wantedGold != b.wantedGold {
			return a.wantedGold > b.wantedGold
		}
		if a.PKCount != b.PKCount {
			return a.PKCount > b.PKCount
		}
		return a.ID < b.ID
	})
	const size = 3
	pages := max(1, (len(targets)+size-1)/size)
	page := min(max(0, q.Page), pages-1)
	rows := make([]map[string]any, 0, size)
	for _, t := range targets[page*size : min(len(targets), (page+1)*size)] {
		rows = append(rows, map[string]any{"id": t.ID, "name": t.Name, "level": t.Level, "pk": t.PKCount, "pool": t.wantedGold, "rev": t.wantedRev, "mine": t == e})
	}
	return map[string]any{"rows": rows, "page": page, "pages": pages, "total": len(targets), "step": c.Step, "cap": c.Cap, "gold": e.Gold, "msg": msg}
}

func (w *World) onWanted(s *net.Session, f proto.Frame) {
	var q wantedRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		if e := w.playerOf(s); e != nil && w.content != nil {
			w.send(e, proto.CmdS2CWanted, f.Seq, w.wanted(e, q))
		}
	})
}
