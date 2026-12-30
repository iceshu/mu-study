package game

import (
	"context"
	"encoding/json"
	"os"
	"testing"

	"mirserver/internal/store"
)

func TestPriceWatch(t *testing.T) {
	w, s, b, r, _ := marketFixture(t)
	watch := func(e *Entity, id, price int) map[string]any { return w.priceWatch(e, priceRequest{"set", id, price}) }
	if watch(r, 201, -1)["items"] != nil || watch(r, 999999, 50)["items"] != nil {
		t.Fatal("invalid watch accepted")
	}
	watch(r, 201, 49)
	watch(s, 201, 999)
	watch(r, 202, 85)
	watch(r, 204, 210)
	mailCount := func(e *Entity, want int) {
		t.Helper()
		m, err := w.mailStore().ListMails(context.Background(), e.AccountID, 50)
		if err != nil || len(m) != want {
			t.Fatalf("mail %+v %v", m, err)
		}
	}
	list := func(price int) int64 {
		t.Helper()
		s.Inv[0] = Item{TplID: 201, Count: 2}
		q := marketRequest{Action: "list", Hours: 24, Price: price, Item: store.MailAttachment{TplID: 201, Count: 2}}
		if out := w.market(s, q); !out.OK {
			t.Fatal(out)
		}
		return w.market(s, marketRequest{Action: "browse"}).Rows[0].ID
	}
	id := list(99)
	mailCount(r, 0)
	mailCount(s, 0)
	if !w.market(s, marketRequest{Action: "cancel", ID: id}).OK {
		t.Fatal("cancel")
	}
	watch(r, 201, 50)
	for i, p := range []int{99, 96, 112, 132, 118, 144, 122, 152, 138, 162, 164, 148, 176, 169} {
		id = list(p)
		q := marketRequest{Action: "buy", ID: id}
		if !w.market(b, q).OK || w.market(b, q).OK {
			t.Fatal("purchase", i)
		}
	}
	mailCount(r, 1)
	data := w.priceWatch(r, priceRequest{Action: "info", ID: 201})
	history := data["history"].([]store.PricePoint)
	if len(history) != 14 || history[0].Unit != 50 || history[13].Unit != 85 || history[0].Sold <= 0 {
		t.Fatal(history)
	}
	if path := os.Getenv("PRICEWATCH_FIXTURE"); path != "" {
		raw, err := json.Marshal(data)
		if err != nil {
			t.Fatal(err)
		}
		if err = os.WriteFile(path, raw, 0600); err != nil {
			t.Fatal(err)
		}
	}
	w.content.PriceWatch.Limit = 3
	if watch(r, 203, 30)["items"] != nil {
		t.Fatal("limit")
	}
	if out := w.priceWatch(r, priceRequest{Action: "remove", ID: 201}); out["count"] != 2 {
		t.Fatal(out)
	}
	for i := 0; i < 8; i++ {
		if !w.market(b, marketRequest{Action: "buy", ID: list(50)}).OK {
			t.Fatal("buy")
		}
	}
	mailCount(r, 1)
	history = w.priceWatch(r, priceRequest{Action: "info", ID: 201})["history"].([]store.PricePoint)
	if len(history) != 20 || history[0].Unit != 56 || history[19].Unit != 25 {
		t.Fatal(history)
	}
}
