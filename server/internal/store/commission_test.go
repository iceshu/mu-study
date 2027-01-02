package store

import (
	"context"
	"path/filepath"
	"testing"
	"time"
)

func TestCommissionLifecycleOwnershipExpiryAndIdempotency(t *testing.T) {
	db := openTemp(t, filepath.Join(t.TempDir(), "commission.db"))
	defer db.Close()
	ctx := context.Background()
	a, err := db.Create(ctx, "owner", "hash", 1)
	if err != nil {
		t.Fatal(err)
	}
	b, err := db.Create(ctx, "crafter", "hash", 1)
	if err != nil {
		t.Fatal(err)
	}
	now := time.Now().Unix()
	c, err := db.CreateCommission(ctx, Commission{Owner: a.ID, OwnerName: "owner", Recipe: 2, Count: 4, Reward: 99, Expires: now + 60})
	if err != nil {
		t.Fatal(err)
	}
	if _, err = db.AcceptCommission(ctx, c.ID, a.ID, now); err == nil {
		t.Fatal("owner accepted own commission")
	}
	if _, err = db.AcceptCommission(ctx, c.ID, b.ID, now); err != nil {
		t.Fatal(err)
	}
	if _, err = db.AcceptCommission(ctx, c.ID, b.ID, now); err == nil {
		t.Fatal("accepted twice")
	}
	if _, err = db.CompleteCommissionWithMail(ctx, c.ID, b.ID, 2, 3, now, MailDraft{AccountID: a.ID, Title: "reward"}); err == nil {
		t.Fatal("wrong output count settled")
	}
	got, err := db.CompleteCommissionWithMail(ctx, c.ID, b.ID, 2, 4, now, MailDraft{AccountID: a.ID, Title: "reward"})
	if err != nil || got.Status != "settled" {
		t.Fatalf("settle: %+v %v", got, err)
	}
	if _, err = db.CompleteCommissionWithMail(ctx, c.ID, b.ID, 2, 4, now, MailDraft{AccountID: a.ID, Title: "reward"}); err == nil {
		t.Fatal("settled twice")
	}
	if err = db.DeleteCommission(ctx, c.ID, a.ID); err == nil {
		t.Fatal("deleted settled commission")
	}
	exp, err := db.CreateCommission(ctx, Commission{Owner: a.ID, OwnerName: "owner", Recipe: 1, Count: 1, Reward: 1, Expires: now + 1})
	if err != nil {
		t.Fatal(err)
	}
	if _, err = db.AcceptCommission(ctx, exp.ID, b.ID, now+2); err == nil {
		t.Fatal("accepted expired commission")
	}
}
