package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/store"
)

func (c *Content) loadSiegeSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg struct{ Gold []int }
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if !validSpeedGold(cfg.Gold) {
		return fmt.Errorf("siegeseason.yaml: expected three descending gold awards 1..1000000")
	}
	c.SiegeSeason = cfg.Gold
	return nil
}

func (r *Realm) settleSiegeSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.SiegeSeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.SiegeSeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{
			AccountID: p.ID, Title: fmt.Sprintf("攻城赛季 · 第%d名", p.Rank),
			Body:        fmt.Sprintf("%s 攻城战累计击杀 %d 次，请查收排名奖励。", month, -p.MS),
			Attachments: []store.MailAttachment{{Gold: c.SiegeSeason[p.Rank-1]}},
		}
	})
	if err != nil {
		r.log.Error("siege season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}

func (w *World) recordSiegeKill(id int64, now time.Time) {
	db, ok := w.players.(*store.SQLiteStore)
	if !ok || id <= 0 || len(w.content.SiegeSeason) == 0 {
		return
	}
	if err := db.RecordWarKill(store.SiegeSeason, raceMonth(now), id); err != nil {
		w.log.Error("siege season kill", "account", id, "err", err)
	}
}
