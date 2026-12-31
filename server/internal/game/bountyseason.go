package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/store"
)

func (c *Content) loadBountySeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg struct{ Gold []int }
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if !validSpeedGold(cfg.Gold) || c.Bounty.Limit == 0 {
		return fmt.Errorf("bountyseason.yaml: expected bounty and three descending gold awards 1..1000000")
	}
	c.BountySeason = cfg.Gold
	return nil
}

func (w *World) bountySeasonBoard(id int64, now time.Time) map[string]any {
	return w.countSeasonBoard(store.BountySeason, w.content.BountySeason, id, now)
}

func (r *Realm) settleBountySeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.BountySeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.BountySeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{
			AccountID: p.ID, Title: fmt.Sprintf("悬赏赛季 · 第%d名", p.Rank),
			Body:        fmt.Sprintf("%s 累计完成悬赏 %d 次，请查收排名奖励。", month, -p.MS),
			Attachments: []store.MailAttachment{{Gold: c.BountySeason[p.Rank-1]}},
		}
	})
	if err != nil {
		r.log.Error("bounty season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
