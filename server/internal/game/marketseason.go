package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/store"
)

func (c *Content) loadMarketSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg struct{ Gold []int }
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if !validSpeedGold(cfg.Gold) {
		return fmt.Errorf("marketseason.yaml: expected three descending gold awards 1..1000000")
	}
	c.MarketSeason = cfg.Gold
	return nil
}

// Called after acquiring the market writer lock, not when the order is placed.
func (w *World) marketSaleMonth() string {
	if w.content == nil || len(w.content.MarketSeason) == 0 {
		return ""
	}
	return raceMonth(time.Now())
}

type marketPlace struct {
	Rank  int    `json:"rank"`
	Name  string `json:"name"`
	Sales int64  `json:"sales"`
}

type marketBoard struct {
	Month string        `json:"month"`
	Gold  []int         `json:"gold"`
	Top   []marketPlace `json:"top"`
	Me    marketPlace   `json:"me"`
}

func (w *World) marketSeasonReply(out marketReply, id int64) marketReply {
	month := w.marketSaleMonth()
	if month == "" {
		out.Msg = "交易赛季未开放"
		return out
	}
	places, err := w.realm.marketDB.RushBoard(store.MarketSeason, month, id)
	if err != nil {
		out.Msg = "交易赛季查询失败，请重试"
		return out
	}
	b := &marketBoard{Month: month, Gold: w.content.MarketSeason, Top: make([]marketPlace, 0, 3)}
	for _, p := range places {
		row := marketPlace{p.Rank, p.Name, -p.MS}
		if p.Rank <= 3 {
			b.Top = append(b.Top, row)
		}
		if p.ID == id {
			b.Me = row
		}
	}
	out.OK, out.Msg, out.Season = true, msgOK, b
	return out
}

func (r *Realm) settleMarketSeason(now time.Time) {
	c := r.currentContent()
	if r.marketDB == nil || c == nil || len(c.MarketSeason) == 0 {
		return
	}
	sent, err := r.marketDB.SettleRush(store.MarketSeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{
			AccountID: p.ID, Title: fmt.Sprintf("交易赛季 · 第%d名", p.Rank),
			Body:        fmt.Sprintf("%s 交易行成交额 %d 金币，请查收排名奖励。", month, -p.MS),
			Attachments: []store.MailAttachment{{Gold: c.MarketSeason[p.Rank-1]}},
		}
	})
	if err != nil {
		r.log.Error("market season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
