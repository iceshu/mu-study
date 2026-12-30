package game

import (
	"context"
	"fmt"
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestCoupleDungeonWeekly(t *testing.T) {
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, t.TempDir()+"/trial.db")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { db.Close() })
	for _, name := range []string{"sun", "moon", "star"} {
		if _, err := db.Create(ctx, name, "hash", 1); err != nil {
			t.Fatal(err)
		}
	}
	p := store.FriendPair{Lo: 1, Hi: 2, Sender: mutual, Points: 200}
	if err := db.SaveFriend(p); err != nil {
		t.Fatal(err)
	}
	r := eventRealmWithMail(t, db)
	arena, err := r.CreateInstance(kindDevilSquare, nil)
	if err != nil {
		t.Fatal(err)
	}
	callWorld(t, arena, func(w *World) error {
		now := time.Now()
		b := r.friends
		if _, msg := w.coupleGate(1, now); msg == "" {
			return fmt.Errorf("unmarried admitted")
		}
		b.Lock()
		b.bonds[1] = store.Marriage{Partner: 2}
		b.bonds[2] = store.Marriage{Partner: 1}
		b.Unlock()
		if k, msg := w.coupleGate(1, now); msg != "" || k != 2 {
			return fmt.Errorf("gate %d %s", k, msg)
		}
		// Exercise the ready check without transferring live sessions.
		lobby := &World{realm: &Realm{friends: b, parties: newPartyBook()}, content: w.content, mapID: "lorencia", ids: w.ids}
		lead, mate := &Entity{AccountID: 1}, &Entity{AccountID: 2}
		m1, m2 := memberOf(lead, lobby.mapID), memberOf(mate, lobby.mapID)
		party := &party{leader: 1, members: []*partyMember{&m1, &m2}}
		roster := lobby.realm.parties.byAccount
		roster[1] = party
		open := proto.DungeonRequest{Action: "open", Couple: true}
		lobby.dungeonLobby(lead, open, now)
		if party.check != nil {
			return fmt.Errorf("non-spouse roster admitted")
		}
		roster[2] = party
		lobby.dungeonLobby(lead, open, now)
		if party.check == nil || !party.check.couple {
			return fmt.Errorf("no couple check")
		}
		confirm := proto.DungeonRequest{Action: "confirm", Check: party.check.id}
		if _, msg := lobby.dungeonLobby(mate, confirm, now); msg == "" {
			return fmt.Errorf("mode mismatch accepted")
		}
		confirm.Couple = true
		lobby.dungeonLobby(mate, confirm, now)
		if fee, ok := party.check.fees[2]; !ok || fee != 0 {
			return fmt.Errorf("missing free confirmation")
		}
		c := w.content.Couple
		a, z := eventPlayer(w, "sun", 20, 7), eventPlayer(w, "moon", 21, 7)
		a.AccountID, z.AccountID = 1, 2
		for _, team := range [][]*Entity{{a}, {a, {AccountID: 3}}, {a, z, a}} {
			if w.launchDungeonMode(team, false, true, now) == "" {
				return fmt.Errorf("invalid team admitted")
			}
		}
		d := &dungeonRun{cfg: c.dungeon(), couple: [2]int64{1, 2}, size: 2, average: 50, seats: map[int64]*Entity{1: nil, 2: z}, ends: now.Add(time.Minute)}
		w.dungeon = d
		w.OnKill = dungeonKill
		w.coupleReward(now)
		d.seats[2] = nil
		if _, msg := w.coupleGate(2, now); msg != "" {
			return fmt.Errorf("disconnect spent clear")
		}
		w.nextWave()
		for _, wave := range d.cfg.Waves {
			for i := 0; i < wave.Count; i++ {
				mob := firstMonster(w, wave.Mob)
				if mob == nil {
					return fmt.Errorf("wave missing")
				}
				w.killMonster(mob, a, now)
			}
			tickDungeon(w, now)
		}
		if !d.done || a.Exp != 0 || a.ach.Clears != 0 {
			return fmt.Errorf("ordinary rewards or missing clear")
		}
		w.coupleReward(now)
		next := hallMonday(now).AddDate(0, 0, 7)
		for _, id := range []int64{1, 2} {
			if _, msg := w.coupleGate(id, next.Add(-time.Second)); msg == "" {
				return fmt.Errorf("early reset")
			}
			if _, msg := w.coupleGate(id, next); msg != "" {
				return fmt.Errorf("no Monday reset")
			}
			if b.users[id].pairs[3-id].Points != 200+c.Intimacy {
				return fmt.Errorf("incorrect shared reward")
			}
		}
		reloaded, err := newFriendBook(db, b.cfg)
		if err != nil {
			return err
		}
		if reloaded.users[1].pairs[2].Points != 200+c.Intimacy {
			return fmt.Errorf("not persisted")
		}
		// A stale pair update must roll back both new weekly locks.
		if _, err := db.ClearCouple(p, next.Format(time.DateOnly), 50); err == nil {
			return fmt.Errorf("stale pair accepted")
		}
		if _, msg := w.coupleGate(1, next); msg != "" {
			return fmt.Errorf("failed transaction spent clear")
		}
		return nil
	})
}
