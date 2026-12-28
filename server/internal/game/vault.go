package game

import (
	"encoding/json"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

// vaultSize is the number of cells in an account's vault (仓库).
const vaultSize = 40

const msgVaultFull = "vault full"

func (w *World) onVaultOpen(sess *net.Session, f proto.Frame) { w.onVault(sess, f, vaultOpen) }
func (w *World) onVaultPut(sess *net.Session, f proto.Frame)  { w.onVault(sess, f, vaultPut) }
func (w *World) onVaultTake(sess *net.Session, f proto.Frame) { w.onVault(sess, f, vaultTake) }

type vaultOp int

const (
	vaultOpen vaultOp = iota
	vaultPut
	vaultTake
)

func (w *World) onVault(sess *net.Session, f proto.Frame, op vaultOp) {
	var req proto.VaultReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CVaultSync, f.Seq, proto.VaultSync{Msg: msgBadPayload})
		return
	}
	seq := f.Seq
	w.post(func(w *World) {
		e := w.playerOf(sess)
		msg := w.vaultDo(e, req.NpcID, req.Slot, op)
		if msg != "" {
			_ = sess.Send(proto.CmdS2CVaultSync, seq, proto.VaultSync{Msg: msg})
			return
		}
		_ = sess.Send(proto.CmdS2CVaultSync, seq, vaultSyncOf(e))
		if op != vaultOpen {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
			w.savePlayer(e)
		}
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
	if !ok || !tpl.Vault {
		return msgNotFound
	}
	if chebyshevXY(e.X, e.Y, npc.X, npc.Y) > talkRange {
		return msgTooFar
	}
	switch op {
	case vaultPut:
		if slot < 0 || slot >= bagCapacity(e) || slotEmpty(e.Inv[slot]) {
			return msgBadSlot
		}
		if !w.addInto(e.Vault[:], e.Inv[slot]) {
			return msgVaultFull
		}
		e.Inv[slot] = Item{}
	case vaultTake:
		if slot < 0 || slot >= vaultSize || slotEmpty(e.Vault[slot]) {
			return msgBadSlot
		}
		if !w.addItem(e, e.Vault[slot]) {
			return msgBagFull
		}
		e.Vault[slot] = Item{}
	}
	return ""
}

func vaultSyncOf(e *Entity) proto.VaultSync {
	out := proto.VaultSync{OK: true, Msg: msgOK, Slots: []proto.InvSlot{}}
	for i, it := range e.Vault {
		if !slotEmpty(it) {
			out.Slots = append(out.Slots, proto.InvSlot{Slot: i, TplID: it.TplID, Count: it.Count, Lvl: it.Level, Exc: it.Exc})
		}
	}
	return out
}
