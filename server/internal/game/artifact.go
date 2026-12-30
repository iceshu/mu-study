package game

import (
	"encoding/json"
	"fmt"
	"os"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

type artifactConfig struct {
	Drop, Attack, Defense int
	Costs                 []int
}

func (c *Content) loadArtifact(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var a artifactConfig
	if err := readYAML(path, &a); err != nil {
		return err
	}
	if a.Drop < 1 || a.Drop > 100 || len(a.Costs) < 2 || len(a.Costs) > 5 || min(a.Attack, a.Defense) < 1 || max(a.Attack, a.Defense) > 100 {
		return fmt.Errorf("artifact.yaml: expected drop 1..100, 2..5 stars and bonuses 1..100")
	}
	for _, cost := range a.Costs {
		if cost < 1 || cost > 9999 {
			return fmt.Errorf("artifact.yaml: cost outside 1..9999")
		}
	}
	c.Artifact = a
	return nil
}

func (a artifactConfig) bonus(stars int) (int, int) {
	if stars < 1 || stars > len(a.Costs) {
		return 0, 0
	}
	return stars * a.Attack, stars * a.Defense
}

type artifactRequest struct {
	Action      string
	Stars, Cost int
}

func (w *World) artifactView(e *Entity, msg string) map[string]any {
	a, p := w.content.Artifact, e.ach.Artifact
	if len(a.Costs) == 0 || p.Stars < 0 || p.Stars > len(a.Costs) {
		return map[string]any{"msg": "神器锻造暂未开放"}
	}
	cost := 0
	if p.Stars < len(a.Costs) {
		cost = a.Costs[p.Stars]
	}
	return map[string]any{"fragments": p.Fragments, "stars": p.Stars, "equipped": p.Equipped, "max": len(a.Costs), "cost": cost, "attack": a.Attack, "defense": a.Defense, "drop": a.Drop, "msg": msg}
}

func (w *World) dropArtifact(e *Entity) {
	a, p := w.content.Artifact, &e.ach.Artifact
	if e.Dead || p.Stars >= len(a.Costs) || p.Fragments >= 99999 || w.rollIntn(100) >= a.Drop {
		return
	}
	p.Fragments++
	e.dirty = true
	w.send(e, proto.CmdS2CArtifact, 0, w.artifactView(e, "获得神器碎片 ×1"))
}

func (w *World) forgeArtifact(e *Entity, q artifactRequest) string {
	a := w.content.Artifact
	next := *e
	p := &next.ach.Artifact
	if e.Dead || w.trades[e.ID] != nil || w.instance {
		return "请先复活、退出副本或结束交易"
	}
	if len(a.Costs) == 0 || p.Stars < 0 || p.Stars > len(a.Costs) || p.Stars != q.Stars {
		return "进度已变化，请刷新"
	}
	var msg string
	switch q.Action {
	case "combine", "upgrade":
		if p.Stars == len(a.Costs) {
			return "已达满星"
		}
		if (q.Action == "combine") != (p.Stars == 0) {
			return msgBadPayload
		}
		cost := a.Costs[p.Stars]
		if q.Cost != cost {
			return "消耗已变化，请重新确认"
		}
		if p.Fragments < cost {
			return "神器碎片不足"
		}
		p.Fragments -= cost
		p.Stars++
		msg = fmt.Sprintf("锻造成功 · %d 星", p.Stars)
	case "equip", "unequip":
		if p.Stars == 0 {
			return "请先合成神器"
		}
		equip := q.Action == "equip"
		if equip == p.Equipped {
			return "装备状态未变化"
		}
		p.Equipped = equip
		msg = "已卸下神器"
		if equip {
			msg = "已装备神器"
		}
	default:
		return msgBadPayload
	}
	w.recompute(&next, false)
	if err := w.persistBag(&next); err != nil {
		return "保存失败，请重试"
	}
	*e = next
	w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
	return msg
}

func (w *World) onArtifact(s *net.Session, f proto.Frame) {
	var q artifactRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		if e := w.playerOf(s); e != nil && w.content != nil {
			msg := ""
			if q.Action != "info" {
				msg = w.forgeArtifact(e, q)
			}
			w.send(e, proto.CmdS2CArtifact, f.Seq, w.artifactView(e, msg))
		}
	})
}
