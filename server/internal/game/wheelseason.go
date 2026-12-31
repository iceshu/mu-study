package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/store"
)

func (c *Content) loadWheelSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg struct{ Gold []int }
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if !validSpeedGold(cfg.Gold) || c.Wheel.Limit == 0 {
		return fmt.Errorf("wheelseason.yaml: expected wheel and three descending gold awards 1..1000000")
	}
	c.WheelSeason = cfg.Gold
	return nil
}

func (r *Realm) settleWheelSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.WheelSeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.WheelSeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{
			AccountID: p.ID, Title: fmt.Sprintf("转盘赛季 · 第%d名", p.Rank),
			Body:        fmt.Sprintf("%s 累计转动幸运转盘 %d 次，请查收排名奖励。", month, -p.MS),
			Attachments: []store.MailAttachment{{Gold: c.WheelSeason[p.Rank-1]}},
		}
	})
	if err != nil {
		r.log.Error("wheel season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
