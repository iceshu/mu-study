package game

import (
	"fmt"
	"mirserver/internal/store"
	"os"
	"time"
)

func (c *Content) loadChainSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg struct {
		Gold []int `yaml:"gold"`
	}
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if !validSpeedGold(cfg.Gold) {
		return fmt.Errorf("chainseason.yaml: expected three descending gold awards 1..1000000")
	}
	c.ChainSeason = cfg.Gold
	return nil
}

func (w *World) persistChainSeason(e *Entity, now time.Time) error {
	if len(w.content.ChainSeason) == 0 || e.AccountID == 0 {
		return w.persistBag(e)
	}
	db, ok := w.players.(*store.SQLiteStore)
	if !ok {
		return w.persistBag(e)
	}
	if err := db.SaveChainCompletion(w.snapshotPlayer(e), raceMonth(now)); err != nil {
		return err
	}
	e.dirty = true
	return nil
}

func (w *World) chainSeasonBoard(id int64, now time.Time) map[string]any {
	return w.countSeasonBoard(store.ChainSeason, w.content.ChainSeason, id, now)
}

func (r *Realm) settleChainSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.ChainSeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.ChainSeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{AccountID: p.ID, Title: fmt.Sprintf("任务链赛季 · 第%d名", p.Rank), Body: fmt.Sprintf("%s 完成每日任务链 %d 次，请查收排名奖励。", month, -p.MS), Attachments: []store.MailAttachment{{Gold: c.ChainSeason[p.Rank-1]}}}
	})
	if err != nil {
		r.log.Error("chain season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
