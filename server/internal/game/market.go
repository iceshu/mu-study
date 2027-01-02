package game

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"slices"
	"strings"
	"time"

	"gopkg.in/yaml.v3"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type MarketConfig struct {
	Burned           int64 `json:"burned" yaml:"-"`
	Goal             int64 `json:"goal" yaml:"-"`
	AuctionHours     []int `json:"auctionHours" yaml:"auctionHours"`
	Increment        int   `json:"increment"`
	ExtensionMinutes int   `json:"extensionMinutes" yaml:"extensionMinutes"`
	ExtensionCap     int   `json:"extensionCap" yaml:"extensionCap"`
	Fee              int   `json:"fee"`
	Tax              int   `json:"tax"`
	Limit            int   `json:"limit"`
	Hours            []int `json:"hours"`
	MaxPrice         int   `json:"maxPrice" yaml:"maxPrice"`
}

func LoadMarketConfig(path string) (MarketConfig, error) {
	var c MarketConfig
	b, err := os.ReadFile(path)
	if err != nil {
		return c, err
	}
	if err = yaml.Unmarshal(b, &c); err != nil {
		return c, err
	}
	if c.Fee < 0 || c.Fee > 100 || c.Tax < 0 || c.Tax >= 100 || c.Limit < 1 || c.MaxPrice < 1 || c.MaxPrice > 1e9 || len(c.Hours) == 0 || slices.Min(c.Hours) < 1 || slices.Max(c.Hours) > 8760 {
		return c, errors.New("invalid market config")
	}
	if len(c.AuctionHours) == 0 || slices.Min(c.AuctionHours) < 1 || slices.Max(c.AuctionHours) > 8760 || c.Increment < 1 || c.Increment > 100 || c.ExtensionMinutes < 1 || c.ExtensionMinutes > 60 || c.ExtensionCap < 1 || c.ExtensionCap > 24 {
		return c, errors.New("invalid auction config")
	}
	return c, nil
}

type StallConfig struct {
	Limit int   `yaml:"limit"`
	Hours []int `yaml:"hours"`
	Tax   int   `yaml:"tax"`
}

func (s StallConfig) valid() bool {
	return s.Limit > 0 && s.Limit <= 20 && s.Tax >= 0 && s.Tax < 100 && len(s.Hours) > 0 && slices.Min(s.Hours) > 0 && slices.Max(s.Hours) <= 8760
}

type marketRequest struct {
	FreeOnly bool                 `json:"freeOnly"`
	Batches  int                  `json:"batches"`
	Rate     int                  `json:"rate"`
	StallID  int64                `json:"stallId"`
	Scope    string               `json:"scope"`
	Auction  bool                 `json:"auction"`
	Buyout   int                  `json:"buyout"`
	MaxDebit int                  `json:"maxDebit"`
	Watching bool                 `json:"watching"`
	Action   string               `json:"action"`
	ID       int64                `json:"id"`
	Slot     int                  `json:"slot"`
	Item     store.MailAttachment `json:"item"` // stale selection guard, never trusted as escrow
	Price    int                  `json:"price"`
	Hours    int                  `json:"hours"`
	Mine     bool                 `json:"mine"`
	Category string               `json:"category"`
	Search   string               `json:"search"`
	Sort     string               `json:"sort"`
	Page     int                  `json:"page"`
}

type marketReply struct {
	Catalog []int             `json:"catalog,omitempty"`
	Sales   []store.StallSale `json:"sales,omitempty"`
	Season  *marketBoard      `json:"season,omitempty"`
	Action  string            `json:"action"`
	OK      bool              `json:"ok"`
	Msg     string            `json:"msg"`
	Config  MarketConfig      `json:"config"`
	Rows    []store.Listing   `json:"rows,omitempty"`
	More    bool              `json:"more"`
	Now     int64             `json:"now"`
}

func (w *World) onMarket(sess *net.Session, f proto.Frame) {
	var q marketRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		_ = sess.Send(proto.CmdS2CMarket, f.Seq, marketReply{Msg: msgBadPayload})
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(sess)
		out := w.market(e, q)
		if out.OK && q.Action == "browse" {
			e.markGuide(guideMarket)
		}
		if out.OK && q.Action != "browse" && q.Action != "season" && q.Action != "watch" && q.Action != "stallSales" {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
		_ = sess.Send(proto.CmdS2CMarket, f.Seq, out)
	})
}

func marketCategory(t ItemTpl) string {
	switch t.Type {
	case "hp", "mp":
		return "消耗"
	case "jewel":
		return "宝石"
	case "equip":
		switch t.Slot {
		case "weapon":
			return "武器"
		case "armor", "boots", "helmet", "gloves", "pants", "shield":
			return "防具"
		}
	}
	return "其他"
}

func (w *World) market(e *Entity, q marketRequest) marketReply {
	now := time.Now().Unix()
	out := marketReply{Action: q.Action, Now: now, Msg: "交易行不可用"}
	if e == nil || e.AccountID <= 0 || w.realm == nil || w.realm.marketDB == nil {
		return out
	}
	db, c := w.realm.marketDB, w.realm.market
	stall := q.Scope == "stall"
	venue := "交易行"
	if stall {
		s := w.content.Stall
		if !s.valid() || q.Auction || q.Action == "bid" || q.Action == "watch" || q.StallID < 0 {
			out.Msg = msgBadPayload
			return out
		}
		venue = "玩家摆摊"
		c = MarketConfig{Limit: s.Limit, Hours: s.Hours, Tax: s.Tax, MaxPrice: c.MaxPrice}
	}
	ctx := context.Background()
	if !stall && (q.Action == "browse" || q.Action == "list" || q.Action == "relist") {
		burned, err := db.TaxToday(ctx, now)
		if err != nil {
			return out
		}
		c.Burned, c.Goal = burned, store.FestivalGoal
		if burned >= c.Goal {
			c.Fee = 0
		}
	}
	out.Config = c
	if q.Action == "season" && !stall {
		return w.marketSeasonReply(out, e.AccountID)
	}
	if stall && q.Action == "stallSales" {
		sales, err := db.StallSales(ctx, e.AccountID)
		if err != nil {
			w.log.Error("stall receipts", "err", err)
			return out
		}
		out.OK, out.Msg, out.Sales = true, msgOK, sales
		return out
	}
	if q.Action == "browse" {
		if q.Page < 0 || q.Page > 100000 || len(q.Search) > 128 || len(q.Category) > 16 {
			out.Msg = msgBadPayload
			return out
		}
		if q.Scope == "orders" {
			for id, t := range w.content.Items {
				if stacks(t) {
					out.Catalog = append(out.Catalog, id)
				}
			}
			slices.Sort(out.Catalog)
		}
		var owner int64
		if stall {
			owner = q.StallID
		}
		if q.Mine {
			owner = e.AccountID
		}
		rows, err := db.BrowseMarket(ctx, owner, q.Category, strings.TrimSpace(q.Search), q.Sort, q.Page, e.AccountID, q.Scope)
		if err != nil {
			w.log.Error("market browse", "err", err)
			return out
		}
		if len(rows) > store.MarketPageSize {
			out.More = true
			rows = rows[:store.MarketPageSize]
		}
		for i := range rows {
			rows[i].Mine = rows[i].Owner == e.AccountID
			rows[i].Rate = tradeRate(c.Tax, rows[i].Origin, w.mapID, rows[i].Price)
			if rows[i].Increment > 0 {
				rows[i].Minimum = minimumBid(rows[i], c.MaxPrice)
			}
		}
		out.OK = true
		out.Rows = rows
		out.Msg = msgOK
		return out
	}
	if e.Dead || w.trades[e.ID] != nil {
		out.Msg = "当前状态无法交易"
		return out
	}
	// Only the world owns this character. Stage inventory and gold on a copy;
	// no observable changes until escrow, player and all mail commit together.
	next := *e
	var err error
	var sent []store.Mail
	switch q.Action {
	case "order":
		t, ok := w.itemTpl(q.Item.TplID)
		if stall || !ok || !stacks(t) || q.Item.Count < 1 || q.Item.Count > stackMax || q.Price < 1 || q.Price > c.MaxPrice || !slices.Contains(c.AuctionHours, q.Hours) {
			out.Msg = msgBadPayload
			return out
		}
		if next.Gold < q.Price {
			out.Msg = errMarketGold.Error()
			return out
		}
		next.Gold -= q.Price
		l := store.Listing{Order: true, Origin: w.mapID, Name: t.Name, Category: marketCategory(t), Price: q.Price, Expires: now + int64(q.Hours)*3600, Item: store.MailAttachment{TplID: q.Item.TplID, Count: q.Item.Count}}
		out.Msg = "求购已发布，金币已托管"
		sent, err = db.PostMarket(ctx, 0, l, c.Limit, w.snapshotPlayer(&next), 0, w.matchOrder(c.Tax, &out))
	case "watch":
		err = db.Watch(ctx, q.ID, e.AccountID, q.Watching)
		out.Msg = "已取消关注"
		if q.Watching {
			out.Msg = "已关注拍卖"
		}
	case "bid":
		sent, err = w.bid(ctx, &next, q, c)
		out.Msg = "出价成功"
	case "list", "relist":
		if q.FreeOnly && c.Fee > 0 {
			out.Msg = "免上架费活动已结束，请刷新"
			return out
		}
		if q.Action == "relist" && (q.Auction || q.ID <= 0) {
			out.Msg = msgBadPayload
			return out
		}
		hours := c.Hours
		if q.Auction {
			hours = c.AuctionHours
			if q.Buyout != 0 && (q.Buyout <= q.Price || q.Buyout > c.MaxPrice) {
				out.Msg = "一口价须高于起拍价且不超过上限"
				return out
			}
		}
		if q.Slot < 0 || q.Slot >= bagCapacity(e) || q.Price < 1 || q.Price > c.MaxPrice || !slices.Contains(hours, q.Hours) {
			out.Msg = "价格、时长或背包位置无效"
			return out
		}
		fee := int((int64(q.Price)*int64(c.Fee) + 99) / 100)
		if e.Gold < fee {
			out.Msg = "上架费不足"
			return out
		}
		next.Gold -= fee
		l := store.Listing{Origin: w.mapID, Stall: stall, Price: q.Price, Expires: now + int64(q.Hours)*3600}
		if q.Action == "relist" {
			out.Msg = "重新上架成功"
			sent, err = db.PostMarket(ctx, q.ID, l, c.Limit, w.snapshotPlayer(&next), w.content.PriceWatch.CooldownMinutes*60, w.matchOrder(c.Tax, &out))
			break
		}
		it := e.Inv[q.Slot]
		t, ok := w.itemTpl(it.TplID)
		a := q.Item
		if !ok || slotEmpty(it) || a.TplID != it.TplID || a.Count != it.Count || a.Level != it.Level || a.Luck != it.Luck || !slices.Equal(a.Exc, it.Exc) {
			out.Msg = "物品已变动，请重新选择"
			return out
		}
		next.Inv[q.Slot] = Item{}
		l.Name, l.Category = t.Name, marketCategory(t)
		l.Item = store.MailAttachment{Pity: it.Pity, Reforge: it.Reforge, TplID: it.TplID, Count: it.Count, Level: it.Level, Luck: it.Luck, Exc: it.Exc}
		if q.Batches != 0 {
			if !stall || !stacks(t) || q.Batches < 1 || q.Batches > it.Count || it.Count%q.Batches != 0 {
				out.Msg = "必须等分整组库存"
				return out
			}
			l.Reserve = q.Batches - 1
			l.Item.Count /= q.Batches
		}
		if q.Auction {
			l.Increment = c.Increment
			l.Buyout = q.Buyout
		}
		out.Msg = "上架成功"
		sent, err = db.PostMarket(ctx, 0, l, c.Limit, w.snapshotPlayer(&next), w.content.PriceWatch.CooldownMinutes*60, w.matchOrder(c.Tax, &out))
	case "buy", "cancel", "fill":
		sent, err = db.Settle(ctx, q.ID, false, func(l store.Listing) (store.Settlement, error) {
			var st store.Settlement
			if l.Stall != stall {
				return st, store.ErrGone
			}
			if l.Order {
				return w.settleOrder(&next, l, q, c, &out)
			}
			if q.Action == "fill" {
				return st, store.ErrGone
			}
			if l.Increment > 0 && (q.Action != "cancel" || l.Bidder != 0) {
				return st, errAuction
			}
			if q.Action == "cancel" {
				if l.Owner != e.AccountID {
					return st, errMarketOwner
				}
				out.Msg = "已下架"
				l.Item.Count *= 1 + l.Reserve
				l.Reserve = 0
			} else {
				if l.Owner == e.AccountID {
					return st, errMarketOwner
				}
				if next.Gold < l.Price {
					return st, errMarketGold
				}
				next.Gold -= l.Price
				next.ach.Trades++
				st.Sold = true
				st.SaleMonth = w.marketSaleMonth()
				tax := int(int64(l.Price) * int64(tradeRate(c.Tax, l.Origin, w.mapID, l.Price)) / 100)
				st.SaleTax = tax
				st.Mail = append(st.Mail, store.MailDraft{
					AccountID: l.Owner, Title: venue + " · 出售成功",
					Body:        fmt.Sprintf("%s 售出，成交 %d，税费 %d。", l.Name, l.Price, tax),
					Attachments: []store.MailAttachment{{Gold: l.Price - tax}},
				})
				out.Msg = "购买成功"
			}
			l.Reserve = 0 // delivery is only the purchased batch (or combined cancellation above)
			it := l.Item
			if !w.addItem(&next, Item{Pity: it.Pity, Reforge: it.Reforge, TplID: it.TplID, Count: it.Count, Level: it.Level, Exc: it.Exc, Luck: it.Luck}) {
				st.Mail = append(st.Mail, marketReturn(l, e.AccountID, out.Msg))
				out.Msg += "，物品已寄至邮箱"
			}
			data := w.snapshotPlayer(&next)
			st.Player = &data
			return st, nil
		})
	default:
		out.Msg = msgBadPayload
		return out
	}
	if err != nil {
		switch err {
		case errFill, errAuction, errBid, store.ErrGone, store.ErrLimit, errMarketOwner, errMarketGold:
			out.Msg = err.Error()
		default:
			w.log.Error("market transaction", "err", err)
			out.Msg = "交易失败，请重试"
		}
		return out
	}
	e.Gold, e.Inv, e.ach, e.codex = next.Gold, next.Inv, next.ach, next.codex
	out.OK = true
	w.realm.notifyMails(sent)
	return out
}

var errMarketOwner = errors.New("不能购买自己的物品或下架他人物品")
var errMarketGold = errors.New("金币不足")

func marketReturn(l store.Listing, owner int64, title string) store.MailDraft {
	venue := "交易行"
	if l.Order {
		return store.MailDraft{AccountID: owner, Title: "求购 · " + title, Body: l.Name, Attachments: []store.MailAttachment{{Gold: l.Price}}}
	}
	if l.Stall {
		l.Item.Count *= 1 + l.Reserve
		venue = "玩家摆摊"
	}
	return store.MailDraft{AccountID: owner, Title: venue + " · " + title, Body: l.Name, Attachments: []store.MailAttachment{l.Item}}
}

func (w *World) expireMarket() {
	ctx := context.Background()
	db := w.realm.marketDB
	if sent, err := db.Ending(ctx, w.realm.market.ExtensionMinutes*60); err != nil {
		w.log.Error("auction reminders", "err", err)
	} else {
		w.realm.notifyMails(sent)
	}
	ids, err := db.ExpiredMarket(ctx)
	if err != nil {
		w.log.Error("market expiry", "err", err)
		return
	}
	for _, id := range ids {
		sent, err := db.Settle(ctx, id, true, func(l store.Listing) (store.Settlement, error) {
			if l.Bidder != 0 {
				return store.Settlement{Sold: true, SaleTax: auctionTax(l, w.realm.market.Tax), SaleMonth: w.marketSaleMonth(), Mail: auctionSale(l, w.realm.market.Tax)}, nil
			}
			return store.Settlement{Mail: []store.MailDraft{marketReturn(l, l.Owner, "到期退回")}}, nil
		})
		if err != nil && err != store.ErrGone {
			w.log.Error("market return", "err", err)
			continue
		}
		w.realm.notifyMails(sent)
	}
}

func (r *Realm) notifyMails(sent []store.Mail) {
	for _, m := range sent {
		sid, online := r.activeCharacters.Load(m.AccountID)
		if !online {
			continue
		}
		session := sid.(string)
		r.mu.Lock()
		dest := r.route[session]
		r.mu.Unlock()
		dest.post(func(w *World) {
			if e := w.entities[w.bySession[session]]; e != nil && e.AccountID == m.AccountID {
				msg := "新邮件：" + m.Title
				if m.Title == outbidTitle && m.Body != "" {
					msg = m.Body
				}
				w.send(e, proto.CmdS2CMailNotify, 0, proto.MailNotify{ID: m.ID, Title: m.Title, Msg: msg})
			}
		})
	}
}
