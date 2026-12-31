package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/store"
)

func (c *Content) loadBeastSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg struct{ Gold []int }
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if !validSpeedGold(cfg.Gold) || c.Beast.Daily == 0 {
		return fmt.Errorf("beastseason.yaml: expected beast arena and three descending gold awards 1..1000000")
	}
	c.BeastSeason = cfg.Gold
	return nil
}

func (r *Realm) settleBeastSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.BeastSeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.BeastSeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{
			AccountID: p.ID, Title: fmt.Sprintf("神兽赛季 · 第%d名", p.Rank),
			Body:        fmt.Sprintf("%s 神兽竞技累计获胜 %d 场，请查收排名奖励。", month, -p.MS),
			Attachments: []store.MailAttachment{{Gold: c.BeastSeason[p.Rank-1]}},
		}
	})
	if err != nil {
		r.log.Error("beast season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
