package game

import (
	"fmt"
	"testing"

	"mirserver/internal/proto"
)

func TestScopedBatches(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		e := &Entity{ID: w.allocID(), X: 56, Y: 48, SpawnIdx: -1}
		initPlayer(e)
		piece := Item{TplID: 1, Count: 1}
		e.Inv[0], e.Inv[1], e.Inv[2] = piece, piece, piece
		q := proto.RecycleReq{Quality: "sell", NpcID: 1, Slots: []int{0, 1}, Token: w.inventorySyncOf(e).BagToken}
		e.Inv[1].Luck = true
		if w.recycleBatch(e, q).OK {
			return fmt.Errorf("stale preview")
		}
		q.Token = bagToken(e)
		if w.recycleBatch(e, q).OK {
			return fmt.Errorf("sold lucky item")
		}
		e.Inv[1].Luck = false
		q.Token = bagToken(e)
		q.Slots = []int{0, 0}
		if w.recycleBatch(e, q).OK {
			return fmt.Errorf("duplicate slots")
		}
		q.Slots = []int{0, 1}
		e.X = 1
		if w.recycleBatch(e, q).OK {
			return fmt.Errorf("remote sale")
		}
		e.X = 56
		if r := w.recycleBatch(e, q); !r.OK || !r.Sold || r.Exp != 0 || r.Gold != 80 || e.Gold != 80 || e.Inv[2].Count != 1 || w.recycleBatch(e, q).OK {
			return fmt.Errorf("sale: %+v", r)
		}
		e.Inv[0] = piece
		q = proto.RecycleReq{Quality: "pick_white", Slots: []int{0}, Token: bagToken(e)}
		if r := w.recycleBatch(e, q); !r.OK || r.Exp != 1 || e.Inv[2].Count != 1 || e.Inv[0].Count != 0 {
			return fmt.Errorf("recycle: %+v", r)
		}
		return nil
	})
}
