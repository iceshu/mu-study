package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/store"
)

func (c *Content) loadRaidSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg struct{ Gold []int }
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if !validSpeedGold(cfg.Gold) {
		return fmt.Errorf("raidseason.yaml: expected three descending gold awards 1..1000000")
	}
	c.RaidSeason = cfg.Gold
	return nil
}

func (r *Realm) settleRaidSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.RaidSeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.RaidSeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{
			AccountID: p.ID, Title: fmt.Sprintf("团本赛季 · 第%d名", p.Rank),
			Body:        fmt.Sprintf("%s 团队副本累计通关 %d 次，请查收排名奖励。", month, -p.MS),
			Attachments: []store.MailAttachment{{Gold: c.RaidSeason[p.Rank-1]}},
		}
	})
	if err != nil {
		r.log.Error("raid season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
