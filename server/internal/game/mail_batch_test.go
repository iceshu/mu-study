package game

import (
	"context"
	"fmt"
	"path/filepath"
	"testing"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestClaimAllPartial(t *testing.T) {
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, filepath.Join(t.TempDir(), "all.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	a, err := db.Create(ctx, "allmail", "hash", 1)
	if err != nil {
		t.Fatal(err)
	}
	r := eventRealmWithMail(t, db)
	put := func(atts ...store.MailAttachment) int64 {
		m, err := db.InsertMail(ctx, store.MailDraft{AccountID: a.ID, Title: "gift", Attachments: atts})
		if err != nil {
			t.Fatal(err)
		}
		return m.ID
	}
	put()
	put(store.MailAttachment{Gold: 20})
	sword := store.MailAttachment{TplID: 1, Count: 1}
	put(sword)
	large := put(store.MailAttachment{Gold: 40}, sword, sword)
	callWorld(t, r.World("lorencia"), func(w *World) error {
		if w.content.MailDays != 30 {
			return fmt.Errorf("mail config: %d", w.content.MailDays)
		}
		e := &Entity{AccountID: a.ID, Name: "allmail", Kind: "player"}
		fillBag(e, 1)
		e.Inv[0] = Item{}
		req := proto.MailClaimReq{Action: "claimAll"}
		res := w.mailAction(e, req)
		if !res.OK || res.Claimed != 2 || res.Skipped != 1 || e.Gold != 20 || e.Inv[0].TplID != 1 {
			return fmt.Errorf("partial %+v gold=%d", res, e.Gold)
		}
		if res = w.mailAction(e, req); res.OK || res.Msg != msgBagFull || e.Gold != 20 {
			return fmt.Errorf("retry %+v", res)
		}
		if n, err := w.mailUnread(ctx, a.ID); err != nil || n != 2 {
			return fmt.Errorf("unread %d %v", n, err)
		}
		if res = w.mailAction(e, proto.MailClaimReq{Action: "deleteRead"}); !res.OK || res.Deleted != 2 {
			return fmt.Errorf("delete %+v", res)
		}
		e.Inv[0], e.Inv[1] = Item{}, Item{}
		if res = w.mailAction(e, req); !res.OK || res.Claimed != 1 || e.Gold != 60 {
			return fmt.Errorf("remaining %+v", res)
		}
		if ok, _ := w.tryClaimMail(e, large); ok {
			return fmt.Errorf("duplicate")
		}
		if saved, err := db.LoadPlayer(ctx, a.ID); err != nil || saved.Gold != 60 || saved.Achievements.Earned != 60 {
			return fmt.Errorf("saved gold %d: %v", saved.Gold, err)
		}
		return nil
	})
}
