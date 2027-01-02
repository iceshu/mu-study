package game

import (
	"fmt"
	"mirserver/internal/store"
)

// Legacy escrow has no origin. Cross-map freight is charged to proceeds only.
func tradeRate(base int, origin, destination string, total int) int {
	if origin == "" || destination == "" || origin == destination {
		return base
	}
	extra := 1
	if total >= 10000 {
		extra = 2
	}
	if total >= 100000 {
		extra = 3
	}
	return min(99, base+extra)
}

func (w *World) settleOrder(next *Entity, l store.Listing, q marketRequest, c MarketConfig, out *marketReply) (store.Settlement, error) {
	var st store.Settlement
	if q.Action == "cancel" && l.Owner == next.AccountID {
		out.Msg = "已撤单，托管金币退至邮箱"
		st.Mail = []store.MailDraft{marketReturn(l, l.Owner, "撤单退款")}
		return st, nil
	}
	if q.Action != "fill" || l.Owner == next.AccountID {
		return st, errMarketOwner
	}
	t, ok := w.itemTpl(l.Item.TplID)
	rate := tradeRate(c.Tax, l.Origin, w.mapID, l.Price)
	if !ok || !stacks(t) || bagCount(next, l.Item.TplID) < l.Item.Count || rate != q.Rate {
		return st, errFill
	}
	for i := 0; i < l.Item.Count; i++ {
		consumeOne(next, l.Item.TplID)
	}
	tax := int(int64(l.Price) * int64(rate) / 100)
	next.ach.Trades++
	p := w.snapshotPlayer(next)
	st.Player = &p
	st.Sold = true
	st.SaleTax = tax
	st.SaleMonth = w.marketSaleMonth()
	st.Mail = []store.MailDraft{
		{AccountID: l.Owner, Title: "求购 · 已到货", Body: l.Name, Attachments: []store.MailAttachment{l.Item}},
		{AccountID: next.AccountID, Title: "求购 · 供货成功", Body: fmt.Sprintf("%s 成交 %d，税费 %d。", l.Name, l.Price, tax), Attachments: []store.MailAttachment{{Gold: l.Price - tax}}},
	}
	out.Msg = "供货成功，金币请查邮件"
	return st, nil
}

func (w *World) matchOrder(base int, out *marketReply) store.Match {
	return func(ask, bid store.Listing, price int) store.Settlement {
		tax := int(int64(price) * int64(tradeRate(base, ask.Origin, bid.Origin, price)) / 100)
		body := fmt.Sprintf("%s × %d · 成交 %d 金，税费 %d 金。", ask.Name, ask.Item.Count, price, tax)
		delivery := []store.MailAttachment{ask.Item}
		if change := bid.Price - price; change > 0 {
			delivery = append(delivery, store.MailAttachment{Gold: change})
			body += fmt.Sprintf(" 买方退差价 %d 金。", change)
		}
		out.Msg = "自动撮合成功，结算请查邮件"
		return store.Settlement{Sold: true, SaleMonth: w.marketSaleMonth(), SaleTax: tax, Mail: []store.MailDraft{
			{AccountID: ask.Owner, Title: "自动撮合 · 售出", Body: body, Attachments: []store.MailAttachment{{Gold: price - tax}}},
			{AccountID: bid.Owner, Title: "自动撮合 · 到货", Body: body, Attachments: delivery},
		}}
	}
}

var errFill = fmt.Errorf("库存不足或税率已变，请刷新")
