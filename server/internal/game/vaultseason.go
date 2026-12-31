package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/store"
)

func (c *Content) loadVaultSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg struct{ Gold []int }
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if !validSpeedGold(cfg.Gold) || c.Heist.Daily == 0 {
		return fmt.Errorf("vaultseason.yaml: expected vault and three descending gold awards 1..1000000")
	}
	c.VaultSeason = cfg.Gold
	return nil
}

func (r *Realm) settleVaultSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.VaultSeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.VaultSeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{
			AccountID: p.ID, Title: fmt.Sprintf("金库赛季 · 第%d名", p.Rank),
			Body:        fmt.Sprintf("%s 累计通关金库 %d 次，请查收排名奖励。", month, -p.MS),
			Attachments: []store.MailAttachment{{Gold: c.VaultSeason[p.Rank-1]}},
		}
	})
	if err != nil {
		r.log.Error("vault season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
