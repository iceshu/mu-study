package game

import (
	"context"
	"encoding/json"
	"errors"
	"slices"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type GuildOpsConfig struct {
	Boss                                 string
	HP, Cost, Base, Cap, Minimum, Reward int
	Duration, Cooldown                   int64
	Zones                                []proto.Territory
	Capacity, GoldCap                    int
	Jewels                               []int
	rules                                store.BankRules
}

func (c *GuildConfig) LoadOps(path string, items map[int]ItemTpl, maps []RealmMap) error {
	o := GuildOpsConfig{Duration: 600, Cooldown: 3600, Capacity: 100, GoldCap: 1000000}
	if err := readYAML(path, &o); err != nil {
		return err
	}
	if c.Map == nil || o.Boss == "" || o.HP < 1 || o.HP > 100000000 || o.Cost < 1 || o.Cost > 100000000 || o.Minimum < 1 || o.Minimum > o.HP || o.HP/o.Minimum >= stackMax || o.Base < 1 || o.Cap < o.Base || o.Cap > o.HP || o.Duration < 10 || o.Cooldown < o.Duration || o.Cooldown > 604800 || items[o.Reward].Type != "jewel" {
		return errors.New("invalid guild summon rules")
	}
	if o.Capacity < 1 || o.Capacity > 10000 || o.GoldCap < 1 || o.GoldCap > 2147483647 || len(o.Jewels) < 1 || len(o.Jewels) > 16 {
		return errors.New("invalid guild bank limits")
	}
	o.rules = store.BankRules{Capacity: o.Capacity, GoldCap: o.GoldCap, Names: map[int]string{}}
	for _, id := range o.Jewels {
		if id <= 0 || items[id].Type != "jewel" || items[id].Name == "" || o.rules.Names[id] != "" {
			return errors.New("invalid guild bank jewel")
		}
		o.rules.Names[id] = items[id].Name
	}
	if o.rules.Names[o.Reward] == "" || len(o.Zones) == 0 || len(o.Zones) > 10 {
		return errors.New("missing reward or territory")
	}
	for _, z := range o.Zones {
		valid := slices.ContainsFunc(maps, func(m RealmMap) bool {
			return m.Def.ID == z.Map && !m.Def.Instance && m.Terrain != nil && m.Terrain.IsWalkable(z.X, z.Y)
		})
		if !valid || z.Node < 1 || z.Node > 5 || z.Radius < 1 || z.Radius > 32 || z.Attack < 1 || z.Attack > 100 {
			return errors.New("invalid guild territory")
		}
	}
	c.Ops = &o
	return nil
}

func (o *GuildOpsConfig) encounter(now int64) store.Encounter {
	return store.Encounter{Summon: proto.Summon{Name: o.Boss, HP: o.HP, Left: o.HP, Status: "idle", Cost: o.Cost, Minimum: o.Minimum, Reward: o.rules.Names[o.Reward]}, Deadline: now + o.Duration, Ready: now + o.Cooldown, Tpl: o.Reward, Base: o.Base, Cap: o.Cap}
}
func (b *guildBook) opsSnapshot(gid int64, held [5]bool, now time.Time) (*proto.GuildOps, error) {
	o := b.cfg.Ops
	v, err := b.db.Encounter(context.Background(), gid)
	if err != nil {
		return nil, err
	}
	if v.Rev == 0 {
		v.Summon = o.encounter(now.Unix()).Summon
	}
	v.Seconds = max(0, v.Deadline-now.Unix())
	v.Cooldown = max(0, v.Ready-now.Unix())
	bank, err := b.db.GuildBank(context.Background(), gid)
	if err != nil {
		return nil, err
	}
	zones := slices.Clone(o.Zones)
	for i, z := range zones {
		zones[i].Owned = held[z.Node-1]
	}
	return &proto.GuildOps{Boss: v.Summon, Zones: zones, Bank: bank, Names: o.rules.Names, Capacity: o.Capacity, GoldCap: o.GoldCap}, nil
}

func (w *World) expireSummons(now time.Time) {
	db := w.realm.guildStore()
	if db == nil || w.realm.guilds.cfg.Ops == nil || now.Before(w.summonPoll) {
		return
	}
	w.summonPoll = now.Add(time.Second)
	for range 8 {
		gid, sent, err := db.ExpireEncounter(context.Background(), now.Unix())
		if err != nil {
			w.log.Error("guild summon expiry", "err", err)
			return
		}
		if gid == 0 {
			return
		}
		w.realm.notifyMails(sent)
		w.realm.guilds.pushGuild(gid)
	}
}

// Captured nodes live in the existing membership bonus cache. No DB reads
// on movement; the weekly boundary invalidates even an idle player's aura.
func (w *World) tickTerritory(now time.Time) {
	if w.realm.guildStore() == nil || w.realm.guilds.cfg.Ops == nil {
		return
	}
	b := w.realm.guilds
	for _, id := range w.bySession {
		e := w.entities[id]
		if e == nil {
			continue
		}
		b.mu.Lock()
		bonus := b.bonus[e.AccountID]
		b.mu.Unlock()
		attack := 0
		if !w.instance && now.Before(bonus.until) {
			for _, z := range b.cfg.Ops.Zones {
				if z.Map == w.mapID && bonus.held[z.Node-1] && chebyshevXY(z.X, z.Y, e.X, e.Y) <= z.Radius {
					attack = max(attack, z.Attack)
				}
			}
		}
		if attack != e.territoryAttack {
			e.territoryAttack = attack
			w.recompute(e, false)
			w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncAt(e, now))
		}
	}
}

func stageGuildDeposit(e *Entity, q proto.GuildOp) error {
	if q.Count <= 0 {
		return store.ErrGuildStale
	}
	if q.Kind == "gold" {
		if e.Gold < q.Count {
			return supplyDenied(msgNotEnoughGold)
		}
		e.Gold -= q.Count
		return nil
	}
	if q.Slot < 0 || q.Slot >= bagCapacity(e) || q.Token != bagToken(e) {
		return store.ErrGuildStale
	}
	item := &e.Inv[q.Slot]
	if item.TplID != q.Tpl || item.Count < q.Count || item.Level != 0 || len(item.Exc) != 0 || item.Luck || item.Pity != 0 || item.Reforge != nil {
		return store.ErrGuildStale
	}
	item.Count -= q.Count
	if item.Count == 0 {
		*item = Item{}
	}
	return nil
}
func (w *World) guildOp(e *Entity, q proto.GuildOp) proto.GuildResult {
	db := w.realm.guildStore()
	if e == nil || e.Dead || db == nil || w.realm.guilds.cfg.Ops == nil || w.trades[e.ID] != nil {
		return proto.GuildResult{Msg: "当前无法操作"}
	}
	o := w.realm.guilds.cfg.Ops
	var sent []store.Mail
	var err error
	ctx := context.Background()
	now := time.Now().Unix()
	switch q.Action {
	case "summon", "strike":
		var start *store.Encounter
		if q.Action == "summon" {
			v := o.encounter(now)
			start = &v
		}
		sent, err = db.FightEncounter(ctx, q.GuildID, e.AccountID, now, q.Rev, start, e.Level+max(e.Atk, e.Matk))
	case "deposit", "withdraw", "approve", "reject", "cancel":
		var next Entity
		sent, err = db.ChangeBank(ctx, e.AccountID, q, o.rules, func() (store.PlayerData, error) {
			next = *e
			if err := stageGuildDeposit(&next, q); err != nil {
				return store.PlayerData{}, err
			}
			return w.snapshotPlayer(&next), nil
		})
		if err == nil && q.Action == "deposit" {
			e.Gold, e.Inv = next.Gold, next.Inv
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
	default:
		return proto.GuildResult{Msg: msgBadPayload}
	}
	if err != nil {
		switch err {
		case store.ErrGuildMemberNotFound:
			return proto.GuildResult{Msg: msgNotInGuild}
		case store.ErrGuildStale, store.ErrGuildFunds, store.ErrGuildDenied, store.ErrBankLimit, store.ErrBankPending, supplyDenied(msgNotEnoughGold):
			return proto.GuildResult{Msg: err.Error()}
		}
		w.log.Error("guild operation", "err", err)
		return proto.GuildResult{Msg: msgGuildNoStore}
	}
	w.realm.notifyMails(sent)
	w.realm.guilds.pushGuild(q.GuildID)
	return proto.GuildResult{OK: true, Msg: "战盟操作成功"}
}
func (w *World) onGuildOp(sess *net.Session, f proto.Frame) {
	var q proto.GuildOp
	if json.Unmarshal(f.Payload, &q) != nil || q.GuildID <= 0 || q.Rev < 0 {
		_ = sess.Send(proto.CmdS2CGuildResult, f.Seq, proto.GuildResult{Msg: msgBadPayload})
		return
	}
	w.post(func(w *World) { _ = sess.Send(proto.CmdS2CGuildResult, f.Seq, w.guildOp(w.playerOf(sess), q)) })
}
