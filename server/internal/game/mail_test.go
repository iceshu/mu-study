package game

import (
	"context"
	"fmt"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/conf"
	"mirserver/internal/store"
)

func eventRealmWithMail(t *testing.T, mails mailDB) *Realm {
	t.Helper()
	maps, err := LoadMaps([]conf.MapDef{
		{ID: "lorencia", Path: "configs/maps/lorencia.tmj"},
		{ID: "bloodcastle", Path: "configs/maps/bloodcastle.tmj", Instance: true},
		{ID: "devilsquare", Path: "configs/maps/devilsquare.tmj", Instance: true},
	}, moduleRoot(t))
	if err != nil {
		t.Fatal(err)
	}
	r, err := NewRealm(RealmOptions{
		Maps: maps, DefaultMap: "lorencia", Content: loadTestContent(t),
		Mails: mails, Players: asPlayerDB(mails), Log: discardLog(),
	})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(r.Stop)
	return r
}

// asPlayerDB returns the sqlite store when it also implements playerDB.
func asPlayerDB(m mailDB) playerDB {
	if p, ok := m.(playerDB); ok {
		return p
	}
	return nil
}

func fillBag(e *Entity, tpl int) {
	for i := range e.Inv {
		e.Inv[i] = Item{TplID: tpl, Count: 1}
	}
}

func TestDevilSquareBagFullGoesToMail(t *testing.T) {
	db, err := store.OpenSQLite(context.Background(), filepath.Join(t.TempDir(), "ds-mail.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	acc, err := db.Create(context.Background(), "dsmail", "hash", 1)
	if err != nil {
		t.Fatal(err)
	}
	if err := db.SavePlayer(context.Background(), store.PlayerData{
		AccountID: acc.ID, Name: "dsmail", Class: 1, Level: 30, HP: 100, MP: 50,
		MapID: "lorencia", X: 20, Y: 20,
	}); err != nil {
		t.Fatal(err)
	}

	r := eventRealmWithMail(t, db)
	def := EventDef{ID: "devilsquare", Name: "恶魔广场", Kind: kindDevilSquare, Map: "devilsquare", LingerSec: 60}
	var s *eventScript
	start := time.Now()
	inst, err := r.CreateInstance("devilsquare", func(w *World) {
		s = newEventScript(w, def, start, start.Add(time.Hour))
	})
	if err != nil {
		t.Fatal(err)
	}
	time.Sleep(300 * time.Millisecond)

	var mailID int64
	callWorld(t, inst, func(w *World) error {
		now := time.Now()
		if s.phase != "fight" {
			return fmt.Errorf("phase %s", s.phase)
		}
		hero := eventPlayer(w, "dsmail", 20, 10)
		hero.AccountID = acc.ID
		fillBag(hero, 1) // starter sword tpl; non-stacking fill
		beforeBless := bagCount(hero, tplBless)
		w.killMonster(firstMonster(w, dsWaveTpls...), hero, now)
		s.finish(w, now)
		if bagCount(hero, tplBless) != beforeBless {
			return fmt.Errorf("bag should stay full of fillers, bless=%d", bagCount(hero, tplBless))
		}
		mails, err := db.ListMails(context.Background(), acc.ID, 10)
		if err != nil {
			return err
		}
		if len(mails) != 1 || len(mails[0].Attachments) < 1 {
			return fmt.Errorf("expected one overflow mail with jewels, got %+v", mails)
		}
		mailID = mails[0].ID
		return nil
	})

	// Clear bag and claim one mail, then reject the duplicate.
	callWorld(t, inst, func(w *World) error {
		var hero *Entity
		for _, e := range w.entities {
			if e.Kind == "player" && e.AccountID == acc.ID {
				hero = e
				break
			}
		}
		if hero == nil {
			return fmt.Errorf("hero gone")
		}
		hero.Inv = [bagSize]Item{}
		ok, msg := w.tryClaimMail(hero, mailID)
		if !ok || msg != msgOK {
			return fmt.Errorf("claim1 ok=%v msg=%s", ok, msg)
		}
		if bagCount(hero, tplBless)+bagCount(hero, tplSoul)+bagCount(hero, tplChaos) < 1 {
			return fmt.Errorf("expected jewel in bag after claim")
		}
		ok, msg = w.tryClaimMail(hero, mailID)
		if ok || msg != msgMailClaimed {
			return fmt.Errorf("claim2 ok=%v msg=%s", ok, msg)
		}
		return nil
	})
}

func TestGiveItemOrMailAndClaimTransaction(t *testing.T) {
	db, err := store.OpenSQLite(context.Background(), filepath.Join(t.TempDir(), "give-mail.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	acc, err := db.Create(context.Background(), "giver", "hash", 1)
	if err != nil {
		t.Fatal(err)
	}
	if err := db.SavePlayer(context.Background(), store.PlayerData{
		AccountID: acc.ID, Name: "giver", Class: 1, Level: 10, HP: 50, MP: 20,
		MapID: "lorencia", X: 10, Y: 10,
	}); err != nil {
		t.Fatal(err)
	}
	r := eventRealmWithMail(t, db)
	w := r.World("lorencia")
	callWorld(t, w, func(w *World) error {
		e := &Entity{ID: w.allocID(), Name: "giver", Kind: "player", X: 10, Y: 10, AccountID: acc.ID}
		initPlayer(e)
		fillBag(e, 1)
		w.entities[e.ID] = e
		w.grid.Add(e.ID, e.X, e.Y)
		if w.giveItemOrMail(e, Item{TplID: tplBless, Count: 1}, "测试奖励", "背包满转邮") {
			return fmt.Errorf("expected mail path")
		}
		mails, err := db.ListMails(context.Background(), acc.ID, 5)
		if err != nil || len(mails) != 1 || len(mails[0].Attachments) != 1 {
			return fmt.Errorf("mails %+v err=%v", mails, err)
		}
		e.Inv = [bagSize]Item{}
		id := mails[0].ID
		if ok, msg := w.tryClaimMail(e, id); !ok || msg != msgOK || bagCount(e, tplBless) != 1 {
			return fmt.Errorf("claim ok=%v msg=%s bless=%d", ok, msg, bagCount(e, tplBless))
		}
		if ok, msg := w.tryClaimMail(e, id); ok || msg != msgMailClaimed {
			return fmt.Errorf("dup ok=%v msg=%s", ok, msg)
		}
		return nil
	})
}

// A lucky drop picked up with a full bag overflows to mail with Luck intact,
// and claiming the mail keeps it.
func TestPickupOverflowKeepsLuckInMail(t *testing.T) {
	db, err := store.OpenSQLite(context.Background(), filepath.Join(t.TempDir(), "luck-mail.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	acc, err := db.Create(context.Background(), "luckmail", "hash", 1)
	if err != nil {
		t.Fatal(err)
	}
	if err := db.SavePlayer(context.Background(), store.PlayerData{
		AccountID: acc.ID, Name: "luckmail", Class: 1, Level: 10, HP: 50, MP: 20,
		MapID: "lorencia", X: 10, Y: 10,
	}); err != nil {
		t.Fatal(err)
	}
	r := eventRealmWithMail(t, db)
	w := r.World("lorencia")
	var mailID int64
	callWorld(t, w, func(w *World) error {
		e := &Entity{ID: w.allocID(), Name: "luckmail", Kind: "player", X: 10, Y: 10, AccountID: acc.ID}
		initPlayer(e)
		fillBag(e, 1)
		w.entities[e.ID] = e
		w.grid.Add(e.ID, e.X, e.Y)
		dropID := w.spawnDrop(e.X, e.Y, Item{TplID: 3, Count: 1, Luck: true}, time.Now()).ID
		ok, msg, _, _, _, _ := w.tryPickUp(e, dropID)
		if !ok || msg != msgOK {
			return fmt.Errorf("overflow pickup ok=%v msg=%s", ok, msg)
		}
		if bagCount(e, 3) != 0 {
			return fmt.Errorf("full bag must not hold the weapon")
		}
		mails, err := db.ListMails(context.Background(), acc.ID, 5)
		if err != nil || len(mails) != 1 || len(mails[0].Attachments) != 1 {
			return fmt.Errorf("mails %+v err=%v", mails, err)
		}
		if a := mails[0].Attachments[0]; a.TplID != 3 || !a.Luck {
			return fmt.Errorf("mail attachment must keep Luck: %+v", a)
		}
		mailID = mails[0].ID
		return nil
	})
	callWorld(t, w, func(w *World) error {
		var hero *Entity
		for _, e := range w.entities {
			if e.Kind == "player" && e.AccountID == acc.ID {
				hero = e
				break
			}
		}
		if hero == nil {
			return fmt.Errorf("hero gone")
		}
		hero.Inv = [bagSize]Item{}
		if ok, msg := w.tryClaimMail(hero, mailID); !ok || msg != msgOK {
			return fmt.Errorf("claim ok=%v msg=%s", ok, msg)
		}
		for _, s := range hero.Inv {
			if s.TplID == 3 {
				if !s.Luck {
					return fmt.Errorf("claimed weapon lost Luck: %+v", s)
				}
				return nil
			}
		}
		return fmt.Errorf("weapon not in bag after claim")
	})
}
