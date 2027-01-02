package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/store"
)

func (c *Content) loadWarSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg struct{ Gold []int }
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if !validSpeedGold(cfg.Gold) {
		return fmt.Errorf("warseason.yaml: expected three descending gold awards 1..1000000")
	}
	c.WarSeason = cfg.Gold
	return nil
}

func (r *Realm) settleWarSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.WarSeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.WarSeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{
			AccountID: p.ID, Title: fmt.Sprintf("盟战赛季 · 第%d名", p.Rank),
			Body:        fmt.Sprintf("%s 盟战累计击杀 %d 次，请查收排名奖励。", month, -p.MS),
			Attachments: []store.MailAttachment{{Gold: c.WarSeason[p.Rank-1]}},
		}
	})
	if err != nil {
		r.log.Error("war season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}

func (w *World) recordWarKill(id int64, now time.Time) {
	// Match credit is independent of whether the monthly board is enabled.
	if w.war.kills == nil {
		w.war.kills = make(map[int64]int)
	}
	w.war.kills[id]++
	db, ok := w.players.(*store.SQLiteStore)
	if !ok || id <= 0 || len(w.content.WarSeason) == 0 {
		return
	}
	if err := db.RecordWarKill(store.WarSeason, raceMonth(now), id); err != nil {
		w.log.Error("war season kill", "account", id, "err", err)
	}
}
