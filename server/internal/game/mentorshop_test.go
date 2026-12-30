package game

import (
	"context"
	"testing"
	"time"
)

func TestMentorShop(t *testing.T) {
	_, b := mentorFixture(t)
	c, err := LoadContent("../../configs")
	if err != nil {
		t.Fatal(err)
	}
	b.cfg = c.Mentor
	pair(t, b, 2, time.Now())
	for _, lv := range []int{50, 50, 100} {
		p := b.online[2]
		p.level = lv
		b.online[2] = p
		if msg := b.progress(b.records[1], b.records[2], false); msg != "" {
			t.Fatal(msg)
		}
	}
	const total = 51*5 + 50 + 100 + 150
	if b.records[1].Points != total || b.records[2].Points != 0 {
		t.Fatal(b.records)
	}
	b.exchange(2, 201, 50, 1)
	b.exchange(1, 999, 50, 1)
	b.exchange(1, 201, 1, 1)
	b.exchange(1, 201, 50, 0)
	if b.records[1].Points != total || b.records[2].ShopSerial != 0 {
		t.Fatal("invalid request committed")
	}
	b.exchange(1, 201, 50, 1)
	fresh, err := newMentorBook(b.db, b.cfg)
	if err != nil {
		t.Fatal(err)
	}
	fresh.exchange(1, 201, 50, 1)
	if m := fresh.records[1]; m.Points != total-50 || m.ShopSerial != 1 {
		t.Fatal(m)
	}
	mails, err := b.db.ListMails(context.Background(), 1, 10)
	if err != nil || len(mails) != 4 {
		t.Fatal(err, mails)
	}
	a := mails[0].Attachments
	if len(a) != 1 || a[0].TplID != 201 || a[0].Count != 1 {
		t.Fatal(a)
	}
	b.db.Close()
	fresh.exchange(1, 202, 80, 2)
	if fresh.records[1].Points != total-50 {
		t.Fatal("failed save changed balance")
	}
}
