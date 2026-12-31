package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/store"
)

func (c *Content) loadSpriteSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg struct{ Gold []int }
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if !validSpeedGold(cfg.Gold) || c.SpriteArena.Daily == 0 {
		return fmt.Errorf("spriteseason.yaml: expected sprite arena and three descending gold awards 1..1000000")
	}
	c.SpriteSeason = cfg.Gold
	return nil
}

func (r *Realm) settleSpriteSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.SpriteSeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.SpriteSeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{
			AccountID: p.ID, Title: fmt.Sprintf("精灵赛季 · 第%d名", p.Rank),
			Body:        fmt.Sprintf("%s 精灵竞技累计获胜 %d 场，请查收排名奖励。", month, -p.MS),
			Attachments: []store.MailAttachment{{Gold: c.SpriteSeason[p.Rank-1]}},
		}
	})
	if err != nil {
		r.log.Error("sprite season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
