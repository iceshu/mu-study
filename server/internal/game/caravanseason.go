package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/store"
)

func (c *Content) loadCaravanSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg struct{ Gold []int }
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if !validSpeedGold(cfg.Gold) || c.Caravan.Capacity == 0 {
		return fmt.Errorf("caravanseason.yaml: expected caravan and three descending gold awards 1..1000000")
	}
	c.CaravanSeason = cfg.Gold
	return nil
}

type caravanPlace struct {
	Rank   int    `json:"rank"`
	Name   string `json:"name"`
	Profit int64  `json:"profit"`
}

func (w *World) caravanSeasonBoard(id int64, month string) map[string]any {
	db, ok := w.players.(*store.SQLiteStore)
	gold := w.content.CaravanSeason
	if !ok || len(gold) == 0 {
		return nil
	}
	places, err := db.RushBoard(store.CaravanSeason, month, id)
	if err != nil {
		return map[string]any{"msg": "商队赛季查询失败，请重试"}
	}
	var me caravanPlace
	top := make([]caravanPlace, 0, 3)
	for _, p := range places {
		row := caravanPlace{p.Rank, p.Name, -p.MS}
		if row.Profit <= 0 {
			row.Rank = 0
		} else if row.Rank <= 3 {
			top = append(top, row)
		}
		if p.ID == id {
			me = row
		}
	}
	return map[string]any{"month": month, "gold": gold, "top": top, "me": me}
}

func (r *Realm) settleCaravanSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.CaravanSeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.CaravanSeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{
			AccountID: p.ID, Title: fmt.Sprintf("商队赛季 · 第%d名", p.Rank),
			Body:        fmt.Sprintf("%s 商队净利润 %d 金币，请查收排名奖励。", month, -p.MS),
			Attachments: []store.MailAttachment{{Gold: c.CaravanSeason[p.Rank-1]}},
		}
	})
	if err != nil {
		r.log.Error("caravan season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
