package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/store"
)

func (c *Content) loadExpeditionSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg struct{ Gold []int }
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if !validSpeedGold(cfg.Gold) || len(c.Expedition) == 0 {
		return fmt.Errorf("expeditionseason.yaml: expected expedition routes and three descending gold awards 1..1000000")
	}
	c.ExpeditionSeason = cfg.Gold
	return nil
}

func (r *Realm) settleExpeditionSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.ExpeditionSeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.ExpeditionSeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{
			AccountID: p.ID, Title: fmt.Sprintf("远征赛季 · 第%d名", p.Rank),
			Body:        fmt.Sprintf("%s 已领取远征战利品 %d 次，请查收排名奖励。", month, -p.MS),
			Attachments: []store.MailAttachment{{Gold: c.ExpeditionSeason[p.Rank-1]}},
		}
	})
	if err != nil {
		r.log.Error("expedition season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
