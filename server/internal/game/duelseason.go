package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/store"
)

func (c *Content) loadDuelSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg struct{ Gold []int }
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if !validSpeedGold(cfg.Gold) || c.Duel.Seconds == 0 {
		return fmt.Errorf("duelseason.yaml: expected duel and three descending gold awards 1..1000000")
	}
	c.DuelSeason = cfg.Gold
	return nil
}

func (w *World) duelSeasonBoard(id int64, now time.Time) map[string]any {
	return w.countSeasonBoard(store.DuelSeason, w.content.DuelSeason, id, now)
}

func (r *Realm) settleDuelSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.DuelSeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.DuelSeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{
			AccountID: p.ID, Title: fmt.Sprintf("切磋赛季 · 第%d名", p.Rank),
			Body:        fmt.Sprintf("%s 切磋获胜 %d 场，请查收排名奖励。", month, -p.MS),
			Attachments: []store.MailAttachment{{Gold: c.DuelSeason[p.Rank-1]}},
		}
	})
	if err != nil {
		r.log.Error("duel season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
