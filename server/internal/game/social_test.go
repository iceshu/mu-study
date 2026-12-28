package game

import (
	"fmt"
	"slices"
	"testing"
	"time"
)

func socialPlayer(w *World, name string, account int64, class, level, x, y int) *Entity {
	e := &Entity{ID: w.allocID(), Name: name, Kind: "player", X: x, Y: y, AccountID: account, SpawnIdx: -1}
	initPlayer(e)
	e.Class, e.Level = class, level
	w.recompute(e, true)
	w.entities[e.ID] = e
	w.grid.Add(e.ID, e.X, e.Y)
	return e
}

// Parties are realm-wide; experience is shared only by members near the kill,
// split by level, with the per-member and all-classes bonuses.
func TestPartyInviteShareAndLeave(t *testing.T) {
	r := newTestRealm(t)
	callWorld(t, r.World("lorencia"), func(w *World) error {
		now := time.Now()
		a := socialPlayer(w, "a", 1, classWarrior, 50, 30, 30)
		b := socialPlayer(w, "b", 2, classMage, 50, 31, 30)
		c := socialPlayer(w, "c", 3, classTaoist, 150, 31, 31)
		if msg := w.partyReply(b, a.ID, true, now); msg != msgNoInvite {
			return fmt.Errorf("accept without invite: %s", msg)
		}
		if msg := w.partyInvite(a, b.ID, now); msg != msgPartyInvited {
			return fmt.Errorf("invite b: %s", msg)
		}
		if msg := w.partyReply(b, a.ID, true, now); msg != msgOK {
			return fmt.Errorf("b accepts: %s", msg)
		}
		if msg := w.partyInvite(c, b.ID, now); msg != msgInParty {
			return fmt.Errorf("invite a member elsewhere: %s", msg)
		}
		if msg := w.partyInvite(b, c.ID, now); msg != msgPartyInvited || w.partyReply(c, b.ID, true, now) != msgOK {
			return fmt.Errorf("c joins through b")
		}
		if got := r.parties.members(c.AccountID); !slices.Equal(got, []int64{1, 2, 3}) {
			return fmt.Errorf("members %v", got)
		}

		// c stands 20 tiles away: a and b share 100 exp +10%, split by level.
		c.X, c.Y = 50, 50
		mob := &Entity{Kind: "monster", X: 30, Y: 31}
		w.shareExp(a, mob, 100)
		if a.Exp != 55 || b.Exp != 55 || c.Exp != 0 {
			return fmt.Errorf("two near: a=%d b=%d c=%d", a.Exp, b.Exp, c.Exp)
		}
		// All three classes near: +20% per extra member +20% set bonus = 140,
		// split 50:50:150.
		c.X, c.Y = 31, 31
		a.Exp, b.Exp = 0, 0
		w.shareExp(a, mob, 100)
		if a.Exp != 28 || b.Exp != 28 || c.Exp != 84 {
			return fmt.Errorf("set bonus: a=%d b=%d c=%d", a.Exp, b.Exp, c.Exp)
		}

		// The leader leaves: b leads; then b leaves and the party ends.
		r.parties.leave(a.AccountID)
		if got := r.parties.members(b.AccountID); !slices.Equal(got, []int64{2, 3}) {
			return fmt.Errorf("after leader left %v", got)
		}
		r.parties.leave(b.AccountID)
		if r.parties.members(c.AccountID) != nil {
			return fmt.Errorf("a party of one survived")
		}
		// Alone again: the killer keeps everything.
		a.Exp = 0
		w.shareExp(a, mob, 100)
		if a.Exp != 100 {
			return fmt.Errorf("solo exp %d", a.Exp)
		}
		return nil
	})
}

func TestPartyFull(t *testing.T) {
	r := newTestRealm(t)
	callWorld(t, r.World("lorencia"), func(w *World) error {
		now := time.Now()
		lead := socialPlayer(w, "lead", 1, classWarrior, 10, 30, 30)
		for i := range partyMax - 1 {
			m := socialPlayer(w, fmt.Sprint("m", i), int64(10+i), classMage, 10, 31, 30)
			if w.partyInvite(lead, m.ID, now) != msgPartyInvited || w.partyReply(m, lead.ID, true, now) != msgOK {
				return fmt.Errorf("member %d did not join", i)
			}
		}
		extra := socialPlayer(w, "extra", 99, classTaoist, 10, 31, 31)
		if msg := w.partyInvite(lead, extra.ID, now); msg != msgPartyFull {
			return fmt.Errorf("sixth invite: %s", msg)
		}
		return nil
	})
}

// Leader kick removes a member (empty PartySync / no party for the kicked);
// non-leaders and self-kick are rejected; remaining members stay in the party.
func TestPartyKick(t *testing.T) {
	r := newTestRealm(t)
	callWorld(t, r.World("lorencia"), func(w *World) error {
		now := time.Now()
		a := socialPlayer(w, "a", 1, classWarrior, 20, 30, 30)
		b := socialPlayer(w, "b", 2, classMage, 20, 31, 30)
		c := socialPlayer(w, "c", 3, classTaoist, 20, 32, 30)
		if w.partyInvite(a, b.ID, now) != msgPartyInvited || w.partyReply(b, a.ID, true, now) != msgOK {
			return fmt.Errorf("a+b")
		}
		if w.partyInvite(a, c.ID, now) != msgPartyInvited || w.partyReply(c, a.ID, true, now) != msgOK {
			return fmt.Errorf("c joins")
		}
		if got := r.parties.members(a.AccountID); !slices.Equal(got, []int64{1, 2, 3}) {
			return fmt.Errorf("trio %v", got)
		}

		// Non-leader cannot kick.
		if msg := w.partyKick(b, c.AccountID); msg != msgNotLeader {
			return fmt.Errorf("non-leader kick: %s", msg)
		}
		// Leader cannot kick self (must leave).
		if msg := w.partyKick(a, a.AccountID); msg != msgCannotKickSelf {
			return fmt.Errorf("self kick: %s", msg)
		}
		// Outsider target.
		if msg := w.partyKick(a, 99); msg != msgNotInParty {
			return fmt.Errorf("missing target: %s", msg)
		}

		// Leader kicks c: c leaves (empty 1061 / nil members); a+b remain.
		if msg := w.partyKick(a, c.AccountID); msg != msgOK {
			return fmt.Errorf("kick c: %s", msg)
		}
		if r.parties.members(c.AccountID) != nil {
			return fmt.Errorf("kicked still in party")
		}
		if got := r.parties.members(a.AccountID); !slices.Equal(got, []int64{1, 2}) {
			return fmt.Errorf("after kick ab %v", got)
		}
		if got := r.parties.members(b.AccountID); !slices.Equal(got, []int64{1, 2}) {
			return fmt.Errorf("b after kick %v", got)
		}

		// Kicking the last teammate dissolves the party (both get empty 1061).
		if msg := w.partyKick(a, b.AccountID); msg != msgOK {
			return fmt.Errorf("kick last: %s", msg)
		}
		if r.parties.members(a.AccountID) != nil || r.parties.members(b.AccountID) != nil {
			return fmt.Errorf("party of one survived after kick")
		}
		return nil
	})
}

// PK needs PK mode outside safe zones and events; a victim may answer its
// attacker; killing an innocent player scores, killing a murderer does not;
// online time forgives; a murderer may drop gear on death.
func TestPKRules(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		now := time.Now()
		w.safe = [][4]int{{40, 45, 59, 64}}
		normal := w.content.Skills[0]
		a := socialPlayer(w, "a", 1, classWarrior, 10, 30, 30)
		b := socialPlayer(w, "b", 2, classWarrior, 10, 31, 30)
		if _, msg := w.attackTarget(a, b.ID, normal); msg != msgPkOff {
			return fmt.Errorf("without pk mode: %s", msg)
		}
		a.PKMode = true
		if _, msg := w.attackTarget(a, b.ID, normal); msg != "" {
			return fmt.Errorf("pk mode: %s", msg)
		}
		b.X, b.Y = 41, 46
		if _, msg := w.attackTarget(a, b.ID, normal); msg != msgSafeZone {
			return fmt.Errorf("target in town: %s", msg)
		}
		b.X, b.Y = 31, 30
		w.instance = true
		if _, msg := w.attackTarget(a, b.ID, normal); msg != msgNoPkInEvents {
			return fmt.Errorf("in an event: %s", msg)
		}
		w.instance = false

		// a hits b to death through the normal damage path: b may answer, a scores.
		b.HP = 1
		w.applyDamage(a, b, 0, 5, now, false)
		if !b.Dead || a.PKCount != 1 || pkLevel(a.PKCount) != 1 {
			return fmt.Errorf("first kill dead=%v pk=%d", b.Dead, a.PKCount)
		}
		if msg := w.pvpBlock(b, a, now); msg != "" {
			return fmt.Errorf("self-defence refused: %s", msg)
		}
		// Self-defence: d starts it, e kills d and scores nothing.
		d := socialPlayer(w, "d", 4, classWarrior, 10, 32, 31)
		e := socialPlayer(w, "e", 5, classWarrior, 10, 33, 31)
		w.notePlayerHit(d, e, now)
		w.notePlayerKill(e, d, now)
		if e.PKCount != 0 {
			return fmt.Errorf("self-defence scored %d", e.PKCount)
		}
		a.PKCount = pkMurderer
		c := socialPlayer(w, "c", 3, classMage, 10, 30, 31)
		w.notePlayerKill(c, a, now)
		if c.PKCount != 0 {
			return fmt.Errorf("killing a murderer scored %d", c.PKCount)
		}

		w.tickPK(pkDecaySec)
		if a.PKCount != pkMurderer-1 {
			return fmt.Errorf("decay left %d", a.PKCount)
		}

		a.PKCount = pkMurderer
		a.Inv[0] = Item{TplID: 101, Count: 3}
		w.rnd = alwaysHigh
		w.murdererDrop(a, now)
		if a.Inv[0].Count != 3 || len(w.drops) != 0 {
			return fmt.Errorf("unlucky roll still dropped")
		}
		w.rnd = alwaysLow
		worn := len(a.Equip)
		w.murdererDrop(a, now)
		lost := slotEmpty(a.Inv[0]) || len(a.Equip) == worn-1
		if !lost || len(w.drops) != 1 {
			return fmt.Errorf("murderer kept everything, drops=%d", len(w.drops))
		}
		return nil
	})
}

// A trade swaps both offers whole, keeps enhancement and options, and does
// nothing when a bag changed underneath or the partner cannot hold it.
func TestTradeExchange(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		now := time.Now()
		a := socialPlayer(w, "a", 1, classWarrior, 10, 30, 30)
		b := socialPlayer(w, "b", 2, classMage, 10, 32, 30)
		a.Inv, b.Inv = [bagSize]Item{}, [bagSize]Item{}
		a.Gold, b.Gold = 100, 50
		sword := Item{TplID: 3, Count: 1, Level: 7, Exc: []string{"excDmg"}}
		a.Inv[0] = sword
		b.Inv[0] = Item{TplID: 101, Count: 5}

		open := func() error {
			if msg := w.tradeRequest(a, b.ID, now); msg != msgTradeAsked {
				return fmt.Errorf("request: %s", msg)
			}
			if msg := w.tradeReply(b, a.ID, true, now); msg != msgOK || w.trades[a.ID] == nil {
				return fmt.Errorf("accept: %s", msg)
			}
			return nil
		}
		if err := open(); err != nil {
			return err
		}
		if msg := w.tradeOffer(a, []int{0}, 30); msg != "" {
			return fmt.Errorf("a offer: %s", msg)
		}
		if msg := w.tradeOffer(b, []int{0}, 0); msg != "" {
			return fmt.Errorf("b offer: %s", msg)
		}
		w.tradeLock(a)
		if w.trades[a.ID] == nil {
			return fmt.Errorf("one lock closed the trade")
		}
		w.tradeLock(b)
		if w.trades[a.ID] != nil || w.trades[b.ID] != nil {
			return fmt.Errorf("trade still open after both locked")
		}
		if a.Gold != 70 || b.Gold != 80 || bagCount(a, 101) != 5 || !sameItem(b.Inv[0], sword) {
			return fmt.Errorf("after trade a=%d b=%d potions=%d b0=%+v", a.Gold, b.Gold, bagCount(a, 101), b.Inv[0])
		}

		// a's offered potions are used up before the exchange.
		if err := open(); err != nil {
			return err
		}
		w.tradeOffer(a, []int{0}, 0)
		a.Inv[0].Count = 4
		w.tradeLock(a)
		w.tradeLock(b)
		if bagCount(a, 101) != 4 || bagCount(b, 101) != 0 || w.trades[a.ID] != nil {
			return fmt.Errorf("changed offer still traded")
		}

		// b's bag cannot take two swords for one free cell.
		for i := range b.Inv {
			b.Inv[i] = Item{TplID: 101, Count: stackMax}
		}
		b.Inv[0] = sword
		a.Inv[1], a.Inv[2] = Item{TplID: 4, Count: 1}, Item{TplID: 5, Count: 1}
		if err := open(); err != nil {
			return err
		}
		w.tradeOffer(a, []int{1, 2}, 0)
		w.tradeOffer(b, []int{0}, 0)
		w.tradeLock(a)
		w.tradeLock(b)
		if a.Inv[1].TplID != 4 || !sameItem(b.Inv[0], sword) {
			return fmt.Errorf("overfull trade moved items")
		}

		b.X = 40
		if msg := w.tradeRequest(a, b.ID, now); msg != msgTooFar {
			return fmt.Errorf("far request: %s", msg)
		}
		return nil
	})
}

// The vault keeper stores whole bag cells and gives them back; stacks merge.
func TestVaultPutTake(t *testing.T) {
	w := newLorenciaWorld(t)
	callWorld(t, w, func(w *World) error {
		keeper, tpl, ok := w.findNPC(2)
		if !ok || !tpl.Vault {
			return fmt.Errorf("npc 2 is not the vault keeper")
		}
		e := socialPlayer(w, "e", 1, classWarrior, 10, 30, 30)
		e.Inv = [bagSize]Item{}
		e.Inv[0] = Item{TplID: 101, Count: 3}
		e.Inv[1] = Item{TplID: 101, Count: 4}
		e.Inv[2] = Item{TplID: 3, Count: 1, Level: 5}
		if msg := w.vaultDo(e, 2, 0, vaultPut); msg != msgTooFar {
			return fmt.Errorf("far from keeper: %s", msg)
		}
		e.X, e.Y = keeper.X, keeper.Y+1
		if msg := w.vaultDo(e, 1, 0, vaultPut); msg != msgNotFound {
			return fmt.Errorf("weapon smith as vault: %s", msg)
		}
		for _, s := range []int{0, 1, 2} {
			if msg := w.vaultDo(e, 2, s, vaultPut); msg != "" {
				return fmt.Errorf("put %d: %s", s, msg)
			}
		}
		if !sameItem(e.Vault[0], Item{TplID: 101, Count: 7}) || e.Vault[1].Level != 5 || !slotEmpty(e.Inv[0]) {
			return fmt.Errorf("vault %+v %+v", e.Vault[0], e.Vault[1])
		}
		if msg := w.vaultDo(e, 2, 5, vaultTake); msg != msgBadSlot {
			return fmt.Errorf("take empty cell: %s", msg)
		}
		if msg := w.vaultDo(e, 2, 1, vaultTake); msg != "" || e.Inv[0].Level != 5 || !slotEmpty(e.Vault[1]) {
			return fmt.Errorf("take back: %s inv0=%+v", msg, e.Inv[0])
		}
		// The vault survives a save and load like the bag.
		data := w.snapshotPlayer(e)
		back := &Entity{ID: w.allocID()}
		w.applyPlayerData(back, data)
		if !sameItem(back.Vault[0], e.Vault[0]) {
			return fmt.Errorf("vault after reload %+v", back.Vault[0])
		}
		return nil
	})
}
