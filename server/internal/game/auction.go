package game

import (
	"context"
	"errors"
	"fmt"

	"mirserver/internal/store"
)

const outbidTitle = "拍卖 · 出价被超越"

var errAuction = errors.New("拍卖须通过竞价购买，有人出价后不可下架")
var errBid = errors.New("出价无效或已领先，请刷新拍卖")

func minimumBid(l store.Listing, limit int) int {
	if l.Bidder == 0 {
		return l.Price
	}
	if l.Price >= limit {
		return 0
	}
	step := int((int64(l.Price)*int64(l.Increment) + 99) / 100)
	next := l.Price + step
	if l.Buyout > 0 {
		next = min(next, l.Buyout)
	}
	if next > limit {
		return 0
	}
	return next
}

func auctionTax(l store.Listing, taxRate int) int {
	return int(int64(l.Price) * int64(tradeRate(taxRate, l.Origin, l.BidMap, l.Price)) / 100)
}
func auctionSale(l store.Listing, taxRate int) []store.MailDraft {
	tax := auctionTax(l, taxRate)
	return []store.MailDraft{
		marketReturn(l, l.Bidder, "竞拍成功"),
		{AccountID: l.Owner, Title: "拍卖 · 成交",
			Body:        fmt.Sprintf("%s 成交 %d，税费 %d。", l.Name, l.Price, tax),
			Attachments: []store.MailAttachment{{Gold: l.Price - tax}}},
	}
}

func (w *World) bid(ctx context.Context, next *Entity, q marketRequest, c MarketConfig) ([]store.Mail, error) {
	return w.realm.marketDB.Bid(ctx, q.ID, func(l *store.Listing, now int64) (store.Settlement, error) {
		var st store.Settlement
		if next.AccountID == l.Owner {
			return st, errMarketOwner
		}
		minimum := minimumBid(*l, c.MaxPrice)
		instant := l.Buyout > 0 && q.Price == l.Buyout
		if minimum == 0 || q.Price < minimum || q.Price > c.MaxPrice || (l.Buyout > 0 && q.Price > l.Buyout) {
			return st, errBid
		}
		cost := q.Price
		if l.Bidder == next.AccountID {
			if !instant {
				return st, errBid
			}
			cost -= l.Price
		} else if l.Bidder != 0 {
			st.Mail = append(st.Mail, store.MailDraft{AccountID: l.Bidder, Title: outbidTitle, Body: fmt.Sprintf("%s 被超越 · %d 金已退至邮箱", l.Name, l.Price), Attachments: []store.MailAttachment{{Gold: l.Price}}})
		}
		// A leader may have been outbid since previewing a discounted buyout.
		if q.MaxDebit > 0 && cost > q.MaxDebit {
			return st, errBid
		}
		if next.Gold < cost {
			return st, errMarketGold
		}
		next.Gold -= cost
		l.Price = q.Price
		l.Bidder = next.AccountID
		l.BidMap = w.mapID
		window := int64(c.ExtensionMinutes) * 60
		if instant {
			st.SaleMonth = w.marketSaleMonth()
			st.SaleTax = auctionTax(*l, c.Tax)
			st.Mail = append(st.Mail, auctionSale(*l, c.Tax)...)
		} else if l.Expires-now <= window && l.Extensions < c.ExtensionCap {
			l.Expires += window
			l.Extensions++
		}
		data := w.snapshotPlayer(next)
		st.Player = &data
		return st, nil
	})
}
