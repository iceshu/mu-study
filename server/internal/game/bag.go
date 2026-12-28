package game

import (
	"context"
	"encoding/json"
	"fmt"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

// BagConfig is configs/bag.yaml. The storage ceiling is a safety bound, not a price rule.
type BagConfig struct {
	Initial int `yaml:"initial"`
	Step    int `yaml:"step"`
	Maximum int `yaml:"maximum"`
	Cost    int `yaml:"cost"`
}

func defaultBagConfig() BagConfig { return BagConfig{40, 8, 80, 50000} }
func (w *World) bagConfig() BagConfig {
	if w != nil && w.content != nil && w.content.Bag.Initial > 0 {
		return w.content.Bag
	}
	return defaultBagConfig()
}
func loadBagConfig(path string) (BagConfig, error) {
	var c BagConfig
	if err := readYAML(path, &c); err != nil {
		return c, err
	}
	if c.Initial < 1 || c.Maximum < c.Initial || c.Maximum > bagSize || c.Step < 1 || c.Cost < 0 {
		return c, fmt.Errorf("invalid bag config: %+v", c)
	}
	return c, nil
}
func bagCapacity(e *Entity) int {
	if e == nil {
		return defaultBagConfig().Initial
	}
	if e.BagCapacity > 0 {
		return min(e.BagCapacity, bagSize)
	}
	return defaultBagConfig().Initial
}
func bagItems(e *Entity) []Item { return e.Inv[:bagCapacity(e)] }
func eBagConfig(e *Entity) BagConfig {
	if e != nil && e.bagConfig.Initial > 0 {
		return e.bagConfig
	}
	return defaultBagConfig()
}

// persistBag commits gold, capacity and contents in the same player document.
func (w *World) persistBag(e *Entity) error {
	if w.players != nil && e.AccountID != 0 {
		if err := w.players.SavePlayer(context.Background(), w.snapshotPlayer(e)); err != nil {
			return err
		}
	}
	e.dirty = true
	return nil
}
func (w *World) tryExpandBag(e *Entity) (bool, string) {
	if e == nil {
		return false, msgNotInGame
	}
	if e.Dead {
		return false, msgDead
	}
	c := w.bagConfig()
	capacity := bagCapacity(e)
	if capacity >= c.Maximum {
		return false, "背包已达上限"
	}
	if e.Gold < c.Cost {
		return false, "金币不足"
	}
	oldCapacity, oldGold := e.BagCapacity, e.Gold
	e.bagConfig = c
	e.BagCapacity = capacity + min(c.Step, c.Maximum-capacity)
	e.Gold -= c.Cost
	if err := w.persistBag(e); err != nil {
		e.BagCapacity, e.Gold = oldCapacity, oldGold
		return false, "保存失败，请重试"
	}
	return true, msgOK
}
func (w *World) onExpandBag(sess *net.Session, f proto.Frame) {
	var req struct{}
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CExpandBagResult, f.Seq, proto.DiscardResult{Msg: msgBadPayload})
		return
	}
	w.post(func(w *World) {
		e := w.playerBySession(sess.ID())
		ok, msg := w.tryExpandBag(e)
		_ = sess.Send(proto.CmdS2CExpandBagResult, f.Seq, proto.DiscardResult{OK: ok, Msg: msg})
		if ok {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
	})
}
