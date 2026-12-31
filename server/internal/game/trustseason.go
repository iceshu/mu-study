package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/store"
)

func (c *Content) loadTrustSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg struct {
		Gold []int `yaml:"gold"`
	}
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if !validSpeedGold(cfg.Gold) {
		return fmt.Errorf("trustseason.yaml: expected three non-increasing gold awards 1..1000000")
	}
	c.TrustSeason = cfg.Gold
	return nil
}

func (r *Realm) settleTrustSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.TrustSeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.TrustSeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{
			AccountID:   p.ID,
			Title:       fmt.Sprintf("托管赛季 · 第%d名", p.Rank),
			Body:        fmt.Sprintf("%s 离线托管完成 %d 项，请查收排名奖励。", month, -p.MS),
			Attachments: []store.MailAttachment{{Gold: c.TrustSeason[p.Rank-1]}},
		}
	})
	if err != nil {
		r.log.Error("trust season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
