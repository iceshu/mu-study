package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/store"
)

func (c *Content) loadFarmSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg struct{ Gold []int }
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if !validSpeedGold(cfg.Gold) || len(c.Farm.Crops) == 0 {
		return fmt.Errorf("farmseason.yaml: expected farm and three descending gold awards 1..1000000")
	}
	c.FarmSeason = cfg.Gold
	return nil
}

func (w *World) farmSeasonBoard(id int64, now time.Time) map[string]any {
	return w.countSeasonBoard(store.FarmSeason, w.content.FarmSeason, id, now)
}

func (r *Realm) settleFarmSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.FarmSeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.FarmSeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{
			AccountID: p.ID, Title: fmt.Sprintf("种植赛季 · 第%d名", p.Rank),
			Body:        fmt.Sprintf("%s 累计收获 %d 次，请查收排名奖励。", month, -p.MS),
			Attachments: []store.MailAttachment{{Gold: c.FarmSeason[p.Rank-1]}},
		}
	})
	if err != nil {
		r.log.Error("farm season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
