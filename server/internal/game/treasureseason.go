package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/store"
)

func (c *Content) loadTreasureSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg struct{ Gold []int }
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if !validSpeedGold(cfg.Gold) || c.Treasure.Cap == 0 {
		return fmt.Errorf("treasureseason.yaml: expected treasure and three descending gold awards 1..1000000")
	}
	c.TreasureSeason = cfg.Gold
	return nil
}

func (w *World) treasureSeasonBoard(id int64, now time.Time) map[string]any {
	return w.countSeasonBoard(store.TreasureSeason, w.content.TreasureSeason, id, now)
}

func (r *Realm) settleTreasureSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.TreasureSeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.TreasureSeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{
			AccountID: p.ID, Title: fmt.Sprintf("寻宝赛季 · 第%d名", p.Rank),
			Body:        fmt.Sprintf("%s 累计挖宝 %d 次，请查收排名奖励。", month, -p.MS),
			Attachments: []store.MailAttachment{{Gold: c.TreasureSeason[p.Rank-1]}},
		}
	})
	if err != nil {
		r.log.Error("treasure season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
