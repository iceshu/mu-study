package game

import (
	"context"
	"encoding/json"
	"fmt"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

const vaultSize = 120

type WarehouseConfig struct {
	BagConfig `yaml:",inline"`
	GoldCap   int `yaml:"gold_cap"`
}

func (c *Content) loadWarehouse(path string) error {
	v := &c.Warehouse
	if err := readYAML(path, v); err != nil {
		return err
	}
	if v.Initial != 40 || v.Maximum < v.Initial || v.Maximum > vaultSize || v.Step < 1 || v.Step > vaultSize || v.Cost <= 0 || v.GoldCap <= 0 || v.GoldCap > 2147483647 {
		return fmt.Errorf("invalid warehouse config: %+v", v)
	}
	return nil
}

func (w *World) onWarehouse(sess *net.Session, f proto.Frame) { w.onVault(sess, f, vaultManage) }

const msgVaultFull = "vault full"

func (w *World) onVaultOpen(sess *net.Session, f proto.Frame) { w.onVault(sess, f, vaultOpen) }
func (w *World) onVaultPut(sess *net.Session, f proto.Frame)  { w.onVault(sess, f, vaultPut) }
func (w *World) onVaultTake(sess *net.Session, f proto.Frame) { w.onVault(sess, f, vaultTake) }

type vaultOp int

const (
	vaultOpen vaultOp = iota
	vaultPut
	vaultTake
	vaultManage
	vaultDeposit
	vaultWithdraw
	vaultExpand
)

func (w *World) onVault(sess *net.Session, f proto.Frame, op vaultOp) {
	var req proto.VaultReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CVaultSync, f.Seq, proto.VaultSync{Msg: msgBadPayload})
		return
	}
	if op == vaultManage {
		switch req.Action {
		case "deposit":
			op = vaultDeposit
		case "withdraw":
			op = vaultWithdraw
		case "expand":
			op = vaultExpand
		default:
			_ = sess.Send(proto.CmdS2CVaultSync, f.Seq, proto.VaultSync{Msg: msgBadPayload})
			return
		}
		req.Slot = req.Amount
	}
	seq := f.Seq
	w.post(func(w *World) {
		e := w.playerOf(sess)
		msg := w.vaultDo(e, req.NpcID, req.Slot, op)
		if msg != "" {
			_ = sess.Send(proto.CmdS2CVaultSync, seq, proto.VaultSync{Msg: msg})
			return
		}
		if op != vaultOpen {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
		_ = sess.Send(proto.CmdS2CVaultSync, seq, w.vaultSyncOf(e))
	})
}

// vaultDo runs one vault command next to a vault keeper: open shows it, put
// moves a whole bag cell in, take moves a whole vault cell out. Stacks merge
// the same way as in the bag; a move that does not fully fit does nothing.
func (w *World) vaultDo(e *Entity, npcID, slot int, op vaultOp) string {
	if e == nil {
		return msgNotInGame
	}
	if e.Dead {
		return msgDead
	}
	npc, tpl, ok := w.findNPC(npcID)
	if w.mapID != "lorencia" || !ok || !tpl.Vault {
		return msgNotFound
	}
	if chebyshevXY(e.X, e.Y, npc.X, npc.Y) > talkRange {
		return msgTooFar
	}
	if op == vaultOpen {
		return ""
	}
	// Stage both fixed arrays on a copy. The world owns this account until
	// disconnect save completes; publish only after the database commit.
	live := e
	next := *e
	e = &next
	c := w.content.Warehouse
	e.VaultCapacity = min(vaultSize, max(c.Initial, e.VaultCapacity))
	amount := slot
	switch op {
	case vaultDeposit:
		if amount <= 0 || amount > e.Gold || amount > c.GoldCap-e.VaultGold {
			return "存入金额无效或超过上限"
		}
		e.Gold -= amount
		e.VaultGold += amount
	case vaultWithdraw:
		if amount <= 0 || amount > e.VaultGold || e.Gold > 2147483647-amount {
			return "取出金额无效或超过上限"
		}
		e.Gold += amount
		e.VaultGold -= amount
	case vaultExpand:
		if e.VaultCapacity >= c.Maximum {
			return "仓库已达上限"
		}
		if e.Gold < c.Cost {
			return "金币不足"
		}
		e.Gold -= c.Cost
		e.VaultCapacity = min(c.Maximum, e.VaultCapacity+c.Step)
	case vaultPut:
		if slot < 0 || slot >= bagCapacity(e) || slotEmpty(e.Inv[slot]) {
			return msgBadSlot
		}
		if !w.addInto(e.Vault[:e.VaultCapacity], e.Inv[slot]) {
			return msgVaultFull
		}
		e.Inv[slot] = Item{}
	case vaultTake:
		if slot < 0 || slot >= e.VaultCapacity || slotEmpty(e.Vault[slot]) {
			return msgBadSlot
		}
		if !w.addItem(e, e.Vault[slot]) {
			return msgBagFull
		}
		e.Vault[slot] = Item{}
	default:
		return msgBadPayload
	}
	if w.players != nil && e.AccountID != 0 {
		db, ok := w.players.(interface {
			SaveWarehouse(context.Context, store.PlayerData) error
		})
		if !ok || db.SaveWarehouse(context.Background(), w.snapshotPlayer(e)) != nil {
			return "仓库保存失败，请重试"
		}
	}
	live.Vault, live.Inv, live.codex = e.Vault, e.Inv, e.codex
	live.Gold, live.VaultGold, live.VaultCapacity = e.Gold, e.VaultGold, e.VaultCapacity
	live.VaultRevision++
	return ""
}

func (w *World) vaultSyncOf(e *Entity) proto.VaultSync {
	c := w.content.Warehouse
	out := proto.VaultSync{
		OK: true, Msg: msgOK, Slots: []proto.InvSlot{},
		Capacity: min(vaultSize, max(c.Initial, e.VaultCapacity)), Maximum: c.Maximum,
		ExpandStep: c.Step, ExpandCost: c.Cost, Gold: e.VaultGold, GoldCap: c.GoldCap,
	}
	for i, it := range e.Vault {
		if !slotEmpty(it) {
			out.Slots = append(out.Slots, proto.InvSlot{Pity: it.Pity, Slot: i, TplID: it.TplID, Count: it.Count, Lvl: it.Level, Exc: it.Exc, Luck: it.Luck})
		}
	}
	return out
}
