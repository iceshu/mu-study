package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/store"
)

func (c *Content) loadDiceSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg struct{ Gold []int }
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if !validSpeedGold(cfg.Gold) || c.Dice.Daily == 0 {
		return fmt.Errorf("diceseason.yaml: expected dice and three descending gold awards 1..1000000")
	}
	c.DiceSeason = cfg.Gold
	return nil
}

func (w *World) persistDice(e *Entity, day string, won bool) error {
	db, ok := w.players.(*store.SQLiteStore)
	if !ok || e.AccountID == 0 || !won || len(w.content.DiceSeason) == 0 {
		return w.persistBag(e)
	}
	if err := db.SaveDiceWin(w.snapshotPlayer(e), day[:len("2006-01")]); err != nil {
		return err
	}
	e.dirty = true
	return nil
}

func (r *Realm) settleDiceSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.DiceSeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.DiceSeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{
			AccountID: p.ID, Title: fmt.Sprintf("骰子赛季 · 第%d名", p.Rank),
			Body:        fmt.Sprintf("%s 骰局累计获胜 %d 场，请查收排名奖励。", month, -p.MS),
			Attachments: []store.MailAttachment{{Gold: c.DiceSeason[p.Rank-1]}},
		}
	})
	if err != nil {
		r.log.Error("dice season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
