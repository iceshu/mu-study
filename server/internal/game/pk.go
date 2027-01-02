package game

import (
	"encoding/json"
	"fmt"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

const (
	// pkMurderer is the PK count at which a name turns red (杀人狂); one kill
	// is a warning (orange).
	pkMurderer = 2
	// pkDecaySec is the online time that forgives one PK point.
	pkDecaySec = 10 * 60
	// selfDefence is how long a player who was hit may hit back without PK
	// mode and without a PK point.
	selfDefence = 60 * time.Second
	pkOutlaw    = 5

	msgPkOff        = "pk off"
	msgSafeZone     = "safe zone"
	msgPartyMember  = "party member"
	msgNoPkInEvents = "no pk here"
)

// White, amber, red, violet. Stats are recomputed from base on each change.
var pkPenalty = [...]int{0, 5, 10, 20}
var pkRisk = [...]int{0, 0, 50, 80}
var pkName = [...]string{"白名", "橙名", "红名", "紫名"}

func pkLevel(count int) int {
	switch {
	case count >= pkOutlaw:
		return 3
	case count >= pkMurderer:
		return 2
	case count > 0:
		return 1
	}
	return 0
}

func (w *World) inSafeZone(x, y int) bool {
	for _, r := range w.safe {
		if x >= r[0] && y >= r[1] && x <= r[2] && y <= r[3] {
			return true
		}
	}
	return false
}

// pvpBlock says why e may not attack player t, or "" when it may.
// Events and safe zones never allow it, party members never hurt each other,
// and outside self-defence the attacker needs PK mode.
func (w *World) pvpBlock(e, t *Entity, now time.Time) string {
	switch {
	case w.war != nil:
		if !w.war.active(now) || e.warGuild == 0 || t.warGuild == 0 || e.warGuild == t.warGuild {
			return "同盟或非战斗时间"
		}
		return ""
	case w.instance:
		return msgNoPkInEvents
	case w.realm != nil && e.AccountID != 0 && w.realm.parties.sameParty(e.AccountID, t.AccountID):
		return msgPartyMember
	case w.inSafeZone(e.X, e.Y) || w.inSafeZone(t.X, t.Y):
		return msgSafeZone
	case !e.PKMode && !e.defending(t.ID, now):
		return msgPkOff
	}
	return ""
}

func (e *Entity) defending(attackerID int64, now time.Time) bool {
	until, ok := e.defendUntil[attackerID]
	return ok && now.Before(until)
}

// notePlayerHit gives the victim the right to answer, unless the victim
// started it.
func (w *World) notePlayerHit(attacker, victim *Entity, now time.Time) {
	if w.war != nil || attacker.defending(victim.ID, now) {
		return
	}
	if victim.defendUntil == nil {
		victim.defendUntil = map[int64]time.Time{}
	}
	for id, until := range victim.defendUntil {
		if !now.Before(until) {
			delete(victim.defendUntil, id)
		}
	}
	victim.defendUntil[attacker.ID] = now.Add(selfDefence)
}

// notePlayerKill scores a player kill: killing someone innocent (not red or
// warned) who was not attacking you adds a PK point.
func (w *World) notePlayerKill(killer, victim *Entity, now time.Time) {
	if w.war != nil {
		if w.pvpBlock(killer, victim, now) == "" {
			w.war.score[killer.warGuild] += w.war.cfg.Kill
			w.war.earn(killer, w.war.cfg.Kill)
			if text := w.war.recordRun(killer, victim); text != "" {
				w.announce(text, "event")
			}
			if w.content != nil {
				amount := w.content.Honor.War
				if w.war.cfg.Slots > 0 {
					amount = w.content.Honor.Siege
					w.recordSiegeKill(killer.AccountID, now)
				} else {
					w.recordWarKill(killer.AccountID, now)
				}
				killer.gainHonor(amount)
			}
		}
		return
	}
	w.contractKill(killer, victim, now)
	if victim.PKCount >= pkMurderer {
		w.claimWanted(killer, victim)
		return
	}
	if victim.PKCount > 0 || killer.defending(victim.ID, now) {
		return
	}
	killer.PKCount++
	killer.pkClock = 0
	// Fund the existing persistent poster from the offender's purse, never mint gold.
	if killer.PKCount >= pkMurderer && w.content != nil && !w.instance {
		c := w.content.Wanted
		fine := min(killer.Gold, c.Step*(pkLevel(killer.PKCount)-1), c.Cap-killer.wantedGold)
		if fine > 0 {
			killer.Gold -= fine
			killer.wantedGold += fine
			killer.wantedRev++
		}
	}
	w.pkChanged(killer)
	if killer.PKCount == pkMurderer || killer.PKCount == pkOutlaw {
		w.announce(fmt.Sprintf("「%s」成为%s！通缉赏金 %d", killer.Name, pkName[pkLevel(killer.PKCount)], killer.wantedGold), "system")
	}
}

// murdererDrop is the red-name death penalty: a chance to drop one random
// item from the bag or the worn gear (wings excluded) where they fell.
func (w *World) murdererDrop(e *Entity, now time.Time) {
	risk := pkRisk[pkLevel(e.PKCount)]
	if risk == 0 || w.instance || w.war != nil || w.inSafeZone(e.X, e.Y) || w.rollIntn(100) >= risk {
		return
	}
	type pick struct {
		bag  int
		slot string
	}
	var picks []pick
	for i, s := range e.Inv {
		if !slotEmpty(s) {
			picks = append(picks, pick{bag: i})
		}
	}
	for slot, it := range e.Equip {
		if slot != "wings" && it.TplID > 0 {
			picks = append(picks, pick{bag: -1, slot: slot})
		}
	}
	if len(picks) == 0 {
		return
	}
	p := picks[w.rollIntn(len(picks))]
	var it Item
	if p.bag >= 0 {
		it = e.Inv[p.bag]
		e.Inv[p.bag] = Item{}
	} else {
		it = e.Equip[p.slot]
		delete(e.Equip, p.slot)
		w.recompute(e, false)
		w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
	}
	w.send(e, proto.CmdS2CSysNotice, 0, proto.SysNotice{Kind: "system", Text: fmt.Sprintf("野外死亡 · 掉落物品 #%d ×%d (%d,%d)", it.TplID, it.Count, e.X, e.Y)})
	info := w.spawnDrop(e.X, e.Y, it, now)
	w.broadcastAt(e.X, e.Y, proto.CmdS2CDropSpawn, proto.DropSpawn{Drops: []proto.DropInfo{info}})
	w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	w.savePlayer(e)
}

// tickPK forgives one PK point per pkDecaySec of online time.
func (w *World) tickPK(dt float64) {
	for _, e := range w.entities {
		if e.Kind != "player" || e.PKCount <= 0 {
			continue
		}
		e.pkClock += dt
		if e.pkClock < pkDecaySec {
			continue
		}
		e.pkClock = 0
		e.PKCount--
		w.pkChanged(e)
	}
}

// pkChanged tells the player, repaints the name for everyone around, and saves.
func (w *World) pkChanged(e *Entity) {
	w.recompute(e, false)
	w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
	level := pkLevel(e.PKCount)
	w.send(e, proto.CmdS2CSysNotice, 0, proto.SysNotice{Kind: "system", Text: fmt.Sprintf("%s · 攻防 -%d%% · 野外掉落 %d%% · 赏金 %d", pkName[level], pkPenalty[level], pkRisk[level], e.wantedGold)})
	w.send(e, proto.CmdS2CPkState, 0, pkStateOf(e))
	w.broadcastAt(e.X, e.Y, proto.CmdS2CAOIspawn, proto.AOISpawn{Entities: w.snapshots([]int64{e.ID})})
	w.savePlayer(e)
}

func pkStateOf(e *Entity) proto.PkState {
	return proto.PkState{On: e.PKMode, Count: e.PKCount, Level: pkLevel(e.PKCount)}
}

func (w *World) onPkMode(sess *net.Session, f proto.Frame) {
	var req proto.PkModeReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		return
	}
	seq := f.Seq
	w.post(func(w *World) {
		e := w.playerOf(sess)
		if e == nil {
			return
		}
		e.PKMode = req.On
		if req.On {
			w.dismount(e)
		}
		_ = sess.Send(proto.CmdS2CPkState, seq, pkStateOf(e))
	})
}
