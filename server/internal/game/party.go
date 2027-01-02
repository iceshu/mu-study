package game

import (
	"encoding/json"
	"sync"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

const (
	partyMax = 10
	// partyInviteTTL is how long an invite can be accepted.
	partyInviteTTL = 30 * time.Second
	// partyExpRange is how close (Chebyshev tiles, same map) a member must be
	// to the kill to share its experience.
	partyExpRange = 10
	// partyBonusPct is the extra experience per additional member sharing a
	// kill; partySetBonusPct is added when three distinct class lines share it (奇迹的
	// 职业组队加成).
	partyBonusPct    = 10
	partySetBonusPct = 20

	msgPartyFull      = "party full"
	msgInParty        = "already in party"
	msgNoInvite       = "no invite"
	msgNotInParty     = "not in party"
	msgPartyDeclined  = "declined"
	msgPartyInvited   = "invited"
	msgNotLeader      = "not leader"
	msgCannotKickSelf = "cannot kick self"
)

// partyMember is one member's last report. Worlds refresh it once a second;
// the book sends 1061 to everyone when something changed.
type partyMember struct {
	fire      proto.Campfire
	entryDay  string
	entries   int
	keystone  int
	accountID int64
	name      string
	class     int
	level     int
	hp, maxHP int
	mapID     string
	sess      *net.Session
}

type party struct {
	lootMode string
	lootNext int
	check    *dungeonCheck
	leader   int64
	members  []*partyMember
}

type partyInvite struct {
	listing *lfgEntry
	from    int64
	at      time.Time
}

// partyBook holds every party of the realm. Members are keyed by account id
// because entity ids change when a player changes map. It has its own lock;
// worlds call it from their goroutines and it sends with Session.Send, which
// is safe from any goroutine.
type partyBook struct {
	mu        sync.Mutex
	byAccount map[int64]*party
	invites   map[int64]partyInvite // invitee account -> invite
}

func newPartyBook() *partyBook {
	return &partyBook{byAccount: map[int64]*party{}, invites: map[int64]partyInvite{}}
}

func memberOf(e *Entity, mapID string) partyMember {
	return partyMember{
		entryDay: e.dungeonUsage.Day, entries: e.dungeonUsage.Used, keystone: e.dungeonUsage.Keystone,
		accountID: e.AccountID, name: e.Name, class: e.Class, level: e.Level,
		hp: e.HP, maxHP: e.MaxHP, mapID: mapID, sess: e.sess,
	}
}

// invite records from's invite to to. The caller sends 1058 on success.
func (b *partyBook) invite(from, to *Entity, now time.Time) string {
	b.mu.Lock()
	defer b.mu.Unlock()
	if b.byAccount[to.AccountID] != nil {
		return msgInParty
	}
	if p := b.byAccount[from.AccountID]; p != nil && len(p.members) >= partyMax {
		return msgPartyFull
	}
	b.invites[to.AccountID] = partyInvite{from: from.AccountID, at: now}
	return ""
}

// accept joins to into from's party, creating it with from as leader.
// Both stand in the world that calls this (mapID).
func (b *partyBook) accept(to, from *Entity, mapID string, now time.Time) string {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.acceptLocked(to, from, mapID, now)
}

func (b *partyBook) acceptLocked(to, from *Entity, mapID string, now time.Time) string {
	inv, ok := b.invites[to.AccountID]
	if !ok || inv.from != from.AccountID || now.Sub(inv.at) > partyInviteTTL {
		return msgNoInvite
	}
	delete(b.invites, to.AccountID)
	if b.byAccount[to.AccountID] != nil {
		return msgInParty
	}
	p := b.byAccount[from.AccountID]
	if l := inv.listing; l != nil && (!now.Before(l.until) || l.owner != from.ID || to.Level < l.minLevel || (l.need != "" && raidRole(to.Class) != l.need) || (p != nil && p.leader != from.AccountID)) {
		return msgNoInvite
	}
	if p == nil {
		lead := memberOf(from, mapID)
		p = &party{leader: from.AccountID, members: []*partyMember{&lead}}
		b.byAccount[from.AccountID] = p
	}
	if len(p.members) >= partyMax {
		return msgPartyFull
	}
	p.cancelCheck()
	m := memberOf(to, mapID)
	p.members = append(p.members, &m)
	b.byAccount[to.AccountID] = p
	b.push(p)
	return ""
}

// decline drops to's invite from from. It reports whether there was one.
func (b *partyBook) decline(to *Entity, from int64) bool {
	b.mu.Lock()
	defer b.mu.Unlock()
	inv, ok := b.invites[to.AccountID]
	if !ok || inv.from != from {
		return false
	}
	delete(b.invites, to.AccountID)
	return true
}

// kick removes target from leader's party. Only the current leader may kick;
// kicking self is rejected (use leave). The kicked member gets an empty 1061;
// if one member would remain the party dissolves (same as leave).
func (b *partyBook) kick(leader, target int64) string {
	b.mu.Lock()
	defer b.mu.Unlock()
	if leader == target {
		return msgCannotKickSelf
	}
	p := b.byAccount[leader]
	if p == nil {
		return msgNotInParty
	}
	if p.leader != leader {
		return msgNotLeader
	}
	if b.byAccount[target] != p {
		return msgNotInParty
	}
	p.cancelCheck()
	var out []*partyMember
	kept := p.members[:0]
	for _, m := range p.members {
		if m.accountID == target {
			out = append(out, m)
			continue
		}
		kept = append(kept, m)
	}
	p.members = kept
	if len(p.members) == 1 {
		out = append(out, p.members[0])
		p.members = nil
	}
	for _, m := range out {
		delete(b.byAccount, m.accountID)
		if m.sess != nil {
			_ = m.sess.Send(proto.CmdS2CPartySync, 0, proto.PartySync{Members: []proto.PartyMember{}})
		}
	}
	if len(p.members) == 0 {
		return msgOK
	}
	b.push(p)
	return msgOK
}

// leave takes account out of its party. Two members left means the party
// ends; a leaving leader hands over to the next member. Whoever is no longer
// in a party gets an empty 1061, the rest the new roster.
func (b *partyBook) leave(account int64) bool {
	b.mu.Lock()
	defer b.mu.Unlock()
	delete(b.invites, account)
	p := b.byAccount[account]
	if p == nil {
		return false
	}
	p.cancelCheck()
	var out []*partyMember
	kept := p.members[:0]
	for _, m := range p.members {
		if m.accountID == account {
			out = append(out, m)
			continue
		}
		kept = append(kept, m)
	}
	p.members = kept
	if len(p.members) == 1 {
		out = append(out, p.members[0])
		p.members = nil
	}
	for _, m := range out {
		delete(b.byAccount, m.accountID)
		if m.sess != nil {
			_ = m.sess.Send(proto.CmdS2CPartySync, 0, proto.PartySync{Members: []proto.PartyMember{}})
		}
	}
	if len(p.members) == 0 {
		return true
	}
	if p.leader == account {
		p.leader = p.members[0].accountID
	}
	b.push(p)
	return true
}

// report refreshes a member from its world (level, hp, map, session) and
// pushes the roster when anything changed.
func (b *partyBook) report(e *Entity, mapID string) {
	b.mu.Lock()
	defer b.mu.Unlock()
	p := b.byAccount[e.AccountID]
	if p == nil {
		return
	}
	for _, m := range p.members {
		if m.accountID != e.AccountID {
			continue
		}
		next := memberOf(e, mapID)
		next.fire = e.fire.status
		if *m != next {
			*m = next
			b.push(p)
		}
		return
	}
}

// members lists the account ids of account's party, account included, or
// nil when it has no party.
func (b *partyBook) members(account int64) []int64 {
	b.mu.Lock()
	defer b.mu.Unlock()
	p := b.byAccount[account]
	if p == nil {
		return nil
	}
	out := make([]int64, len(p.members))
	for i, m := range p.members {
		out[i] = m.accountID
	}
	return out
}

func (b *partyBook) sameParty(a, c int64) bool {
	b.mu.Lock()
	defer b.mu.Unlock()
	p := b.byAccount[a]
	return p != nil && p == b.byAccount[c]
}

// chatRecipients lists account ids of online party members (sess != nil),
// account included. Nil when account is not in a party.
func (b *partyBook) chatRecipients(account int64) []int64 {
	b.mu.Lock()
	defer b.mu.Unlock()
	p := b.byAccount[account]
	if p == nil {
		return nil
	}
	out := make([]int64, 0, len(p.members))
	for _, m := range p.members {
		if m != nil && m.sess != nil {
			out = append(out, m.accountID)
		}
	}
	return out
}

// broadcastChat delivers 1014 to every online member of account's party.
func (b *partyBook) broadcastChat(account int64, msg proto.ChatMsg, skip map[int64]bool) {
	b.mu.Lock()
	defer b.mu.Unlock()
	p := b.byAccount[account]
	if p == nil {
		return
	}
	for _, m := range p.members {
		if m != nil && m.sess != nil && !skip[m.accountID] {
			_ = m.sess.Send(proto.CmdS2CChat, 0, msg)
		}
	}
}

// push sends the roster to every member. Caller holds mu.
func (b *partyBook) push(p *party) {
	msg := proto.PartySync{LootMode: p.lootMode, LeaderID: p.leader, Members: make([]proto.PartyMember, len(p.members))}
	for i, m := range p.members {
		msg.Members[i] = proto.PartyMember{
			AccountID: m.accountID, Name: m.name, Class: m.class, Level: m.level,
			HP: m.hp, MaxHP: m.maxHP, MapID: m.mapID,
		}
	}
	for _, m := range p.members {
		if m.sess != nil {
			personal := msg
			if m.fire.Cap > 0 {
				status := m.fire
				personal.Campfire = &status
			}
			_ = m.sess.Send(proto.CmdS2CPartySync, 0, personal)
		}
	}
}

// ---------------------------------------------------------------- world side

func (w *World) onPartyInvite(sess *net.Session, f proto.Frame) {
	var req proto.PartyInviteReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CPartyResult, f.Seq, proto.PartyResult{Msg: msgBadPayload})
		return
	}
	seq := f.Seq
	w.post(func(w *World) {
		msg := w.partyInvite(w.playerOf(sess), req.TargetID, time.Now())
		_ = sess.Send(proto.CmdS2CPartyResult, seq, proto.PartyResult{OK: msg == msgPartyInvited, Msg: msg})
	})
}

func (w *World) partyInvite(e *Entity, targetID int64, now time.Time) string {
	if e == nil {
		return msgNotInGame
	}
	t := w.entities[targetID]
	if w.realm == nil || t == nil || t.Kind != "player" || t.ID == e.ID || !w.inView(e.X, e.Y, t.ID) {
		return msgInvalidTarget
	}
	return w.invitePartyMember(e, t, now)
}

func (w *World) invitePartyMember(e, t *Entity, now time.Time) string {
	if w.blocked(e.AccountID, t.AccountID) {
		return msgInvalidTarget
	}
	if msg := w.realm.parties.invite(e, t, now); msg != "" {
		return msg
	}
	w.send(t, proto.CmdS2CPartyInvite, 0, proto.PartyInvite{FromID: e.ID, FromName: e.Name})
	return msgPartyInvited
}

func (w *World) onPartyReply(sess *net.Session, f proto.Frame) {
	var req proto.PartyReplyReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CPartyResult, f.Seq, proto.PartyResult{Msg: msgBadPayload})
		return
	}
	seq := f.Seq
	w.post(func(w *World) {
		msg := w.partyReply(w.playerOf(sess), req.FromID, req.Accept, time.Now())
		_ = sess.Send(proto.CmdS2CPartyResult, seq, proto.PartyResult{OK: msg == msgOK, Msg: msg})
	})
}

// partyReply answers an invite. The inviter must still be in this world
// (it was in view when it invited).
func (w *World) partyReply(e *Entity, fromID int64, accept bool, now time.Time) string {
	if e == nil || w.realm == nil {
		return msgNotInGame
	}
	from := w.entities[fromID]
	if from == nil || from.Kind != "player" {
		return msgNoInvite
	}
	if !accept {
		if w.realm.parties.decline(e, from.AccountID) {
			w.send(from, proto.CmdS2CPartyResult, 0, proto.PartyResult{Msg: msgPartyDeclined})
		}
		return msgOK
	}
	if w.blocked(e.AccountID, from.AccountID) {
		return msgNoInvite
	}
	if msg := w.realm.parties.accept(e, from, w.mapID, now); msg != "" {
		return msg
	}
	return msgOK
}

func (w *World) onPartyLeave(sess *net.Session, f proto.Frame) {
	seq := f.Seq
	w.post(func(w *World) {
		e := w.playerOf(sess)
		msg := msgNotInParty
		if e != nil && w.realm != nil && w.realm.parties.leave(e.AccountID) {
			msg = msgOK
		}
		_ = sess.Send(proto.CmdS2CPartyResult, seq, proto.PartyResult{OK: msg == msgOK, Msg: msg})
	})
}

func (w *World) onPartyKick(sess *net.Session, f proto.Frame) {
	var req proto.PartyKickReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CPartyResult, f.Seq, proto.PartyResult{Msg: msgBadPayload})
		return
	}
	seq := f.Seq
	w.post(func(w *World) {
		msg := w.partyKick(w.playerOf(sess), req.TargetAccountID)
		_ = sess.Send(proto.CmdS2CPartyResult, seq, proto.PartyResult{OK: msg == msgOK, Msg: msg})
	})
}

func (w *World) partyKick(e *Entity, targetAccount int64) string {
	if e == nil || w.realm == nil {
		return msgNotInGame
	}
	return w.realm.parties.kick(e.AccountID, targetAccount)
}

// tickParty reports this world's players to the party book once a second,
// so members on other maps see current hp and level.
func (w *World) tickParty(dt float64) {
	if w.realm == nil {
		return
	}
	w.partyClock += dt
	if w.partyClock < 1 {
		return
	}
	w.partyClock = 0
	now := time.Now()
	w.pruneLFG(now)
	w.tickCampfire(now)
	for _, e := range w.entities {
		if e.Kind == "player" && e.AccountID != 0 {
			w.realm.parties.report(e, w.mapID)
			w.reportMarriage(e)
		}
	}
}

// shareExp gives a kill's experience to the killer's party members on this
// map near the kill, split by level, with a bonus per extra member (and more
// when three distinct class lines are there). Without a party it is grantExp.
func (w *World) shareExp(killer, mob *Entity, exp int) {
	exp = w.blessedExp(exp)
	var accounts []int64
	if w.realm != nil && killer.AccountID != 0 {
		accounts = w.realm.parties.members(killer.AccountID)
	}
	in := map[int64]bool{}
	for _, a := range accounts {
		in[a] = true
	}
	var near []*Entity
	classes := map[int]bool{}
	levels := 0
	for _, e := range w.entities {
		if e.Kind != "player" || e.Dead || !in[e.AccountID] {
			continue
		}
		if chebyshevXY(e.X, e.Y, mob.X, mob.Y) > partyExpRange {
			continue
		}
		near = append(near, e)
		classes[w.rootClassOf(e.Class)] = true
		levels += max(e.Level, 1)
	}
	if len(near) < 2 {
		w.grantExp(killer, exp)
		return
	}
	bonus := 100 + partyBonusPct*(len(near)-1)
	if len(classes) >= 3 {
		bonus += partySetBonusPct
	}
	// Resolve on the same living roster as XP; ExpGain also syncs HP/MP.
	aura := w.totemAura(near)
	total := exp * (bonus + aura[0]) / 100
	for _, e := range near {
		e.HP = min(e.MaxHP, e.HP+aura[1])
		e.MP = min(e.MaxMP, e.MP+aura[2])
		w.grantExp(e, max(1, total*max(e.Level, 1)/levels))
	}
}
