package game

import (
	"fmt"
	"os"

	"mirserver/internal/proto"
)

type FirstReward struct {
	ID    int    `json:"id"`
	Kind  string `json:"kind"`
	Floor int    `json:"floor"`
	Gold  int    `json:"gold"`
	Exp   int    `json:"exp"`
}

type firstRow struct {
	FirstReward
	Name    string `json:"name"`
	Clear   bool   `json:"clear"`
	Claimed bool   `json:"claimed"`
}

var firstNames = map[string]string{kindBloodCastle: "血色城堡", kindDevilSquare: "恶魔广场", "party": "组队副本", "secret": "秘境", "tower": "万魔塔"}

func (c *Content) loadFirstClear(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var rewards []FirstReward
	if err := readYAML(path, &rewards); err != nil {
		return err
	}
	seen := map[string]bool{}
	var ids uint64
	for _, r := range rewards {
		key := fmt.Sprintf("%s:%d", r.Kind, r.Floor)
		if r.ID < 1 || r.ID > 64 || ids&r.bit() != 0 || seen[key] || firstNames[r.Kind] == "" ||
			r.Floor < 0 || r.Floor > towerTop || (r.Kind == "tower") != (r.Floor > 0) ||
			r.Gold < 1 || r.Gold > 1000000 || r.Exp < 1 || r.Exp > 1000000 {
			return fmt.Errorf("firstclear.yaml: invalid or duplicate reward %d (%s)", r.ID, key)
		}
		ids |= r.bit()
		seen[key] = true
	}
	c.FirstClear = rewards
	return nil
}

func (r FirstReward) bit() uint64 { return 1 << (r.ID - 1) }

func (w *World) firstRows(e *Entity) []firstRow {
	rows := make([]firstRow, 0, len(w.content.FirstClear))
	for _, r := range w.content.FirstClear {
		row := firstRow{FirstReward: r, Name: firstNames[r.Kind], Claimed: e.ach.FirstClaimed&r.bit() != 0}
		switch r.Kind {
		case kindBloodCastle:
			row.Clear = e.ach.CastleWon
		case kindDevilSquare:
			row.Clear = e.ach.SquareBest > 0
		case "party":
			row.Clear = e.ach.Clears > 0
		case "secret":
			row.Clear = e.ach.SecretWon || e.secret.Best > 0
		case "tower":
			row.Clear = e.tower.Best >= r.Floor
		}
		rows = append(rows, row)
	}
	return rows
}

func (w *World) claimFirst(e *Entity, id int) string {
	if e.Dead || w.instance || w.trades[e.ID] != nil {
		return "请先复活、退出副本或结束交易"
	}
	for _, r := range w.firstRows(e) {
		if r.ID != id {
			continue
		}
		if r.Claimed {
			return "已领取首通奖励"
		}
		if !r.Clear {
			return "尚未通关"
		}
		gold, ok := addGold(e.Gold, r.Gold)
		if !ok {
			return "金币已达上限"
		}
		next := *e
		next.ach.FirstClaimed |= r.bit()
		next.Gold = gold
		next.ach.Earned += r.Gold
		leveled := w.applyExp(&next, r.Exp)
		if err := w.persistBag(&next); err != nil {
			return "保存失败，请重试"
		}
		*e = next
		w.sendExpGain(e, leveled)
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		return fmt.Sprintf("首通奖励已领取 · 金币 +%d · 经验 +%d", r.Gold, r.Exp)
	}
	return msgBadPayload
}
