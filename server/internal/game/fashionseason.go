package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/store"
)

func (c *Content) loadFashionSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg struct{ Gold []int }
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if !validSpeedGold(cfg.Gold) || len(c.Fashion.Gold) == 0 {
		return fmt.Errorf("fashionseason.yaml: expected fashion show and three descending gold awards 1..1000000")
	}
	c.FashionSeason = cfg.Gold
	return nil
}

func (r *Realm) settleFashionSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.FashionSeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.FashionSeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{
			AccountID: p.ID, Title: fmt.Sprintf("时装赛季 · 第%d名", p.Rank),
			Body:        fmt.Sprintf("%s 时装秀累计收到 %d 票，请查收排名奖励。", month, -p.MS),
			Attachments: []store.MailAttachment{{Gold: c.FashionSeason[p.Rank-1]}},
		}
	})
	if err != nil {
		r.log.Error("fashion season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
