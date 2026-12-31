package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/store"
)

func (c *Content) loadEscortSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg struct{ Gold []int }
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if !validSpeedGold(cfg.Gold) || c.Escort.Cap == 0 {
		return fmt.Errorf("escortseason.yaml: expected escort and three descending gold awards 1..1000000")
	}
	c.EscortSeason = cfg.Gold
	return nil
}

func (w *World) escortSeasonBoard(id int64, now time.Time) map[string]any {
	return w.countSeasonBoard(store.EscortSeason, w.content.EscortSeason, id, now)
}

func (r *Realm) settleEscortSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.EscortSeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.EscortSeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{
			AccountID: p.ID, Title: fmt.Sprintf("押镖赛季 · 第%d名", p.Rank),
			Body:        fmt.Sprintf("%s 累计送达 %d 次，请查收排名奖励。", month, -p.MS),
			Attachments: []store.MailAttachment{{Gold: c.EscortSeason[p.Rank-1]}},
		}
	})
	if err != nil {
		r.log.Error("escort season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
