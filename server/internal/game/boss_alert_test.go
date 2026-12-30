package game

import (
	"context"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestBossAlertSubscriptionAndWarning(t *testing.T) {
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, filepath.Join(t.TempDir(), "alert.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	account, err := db.Create(ctx, "alert", "hash", 1)
	if err != nil {
		t.Fatal(err)
	}
	var cfg Content
	if err := cfg.loadBossAlert("../../configs/bossalert.yaml"); err != nil || cfg.BossAlertSec != 300 {
		t.Fatalf("lead %d: %v", cfg.BossAlertSec, err)
	}
	r := &Realm{mails: db}
	due := time.Date(2026, 12, 1, 19, 30, 0, 0, shanghai)
	row := proto.BossRow{ID: "world:dark", Name: "暗黑魔王", Map: "lorencia", NextMS: due.UnixMilli()}
	r.recordBoss(row, true)
	set := func(id string, on bool) proto.BossAlerts {
		return r.bossAlerts(account.ID, 300, proto.BossAlertReq{ID: id, Enabled: &on})
	}
	if v := set("fake", true); v.Msg == "" || len(v.IDs) != 0 {
		t.Fatal(v)
	}
	for range 2 {
		if v := set(row.ID, true); v.Msg != "" || len(v.IDs) != 1 || v.IDs[0] != row.ID {
			t.Fatal(v)
		}
	}
	if v := r.bossAlerts(account.ID, 300, proto.BossAlertReq{}); v.WarningSec != 300 || len(v.IDs) != 1 {
		t.Fatal(v)
	}
	check := func(now time.Time, n int) {
		t.Helper()
		r.tickBossAlerts(now, 300)
		mails, err := db.ListMails(ctx, account.ID, 10)
		if err != nil || len(mails) != n {
			t.Fatalf("%v: want %d mail, got %+v err %v", now, n, mails, err)
		}
		if n > 0 && (!strings.Contains(mails[0].Body, row.Name) || !strings.Contains(mails[0].Body, due.Add(time.Duration(n-1)*time.Minute).Format("15:04")) || len(mails[0].Attachments) > 0) {
			t.Fatal(mails)
		}
	}
	check(due.Add(-301*time.Second), 0)
	check(due.Add(-300*time.Second), 1)
	r.recordBoss(row, true)
	check(due.Add(-time.Second), 1)
	check(due, 1)
	row.NextMS = due.Add(time.Minute).UnixMilli()
	r.recordBoss(row, true)
	check(due.Add(time.Second), 2)
	if v := set(row.ID, false); v.Msg != "" || len(v.IDs) != 0 {
		t.Fatal(v)
	}
	row.NextMS = due.Add(2 * time.Minute).UnixMilli()
	r.recordBoss(row, true)
	check(due.Add(time.Minute), 2)
}
