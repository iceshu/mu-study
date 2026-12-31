package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/store"
)

func (c *Content) loadPacketSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg struct{ Gold []int }
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if !validSpeedGold(cfg.Gold) {
		return fmt.Errorf("packetseason.yaml: expected three descending gold awards 1..1000000")
	}
	c.PacketSeason = cfg.Gold
	return nil
}

func (r *Realm) settlePacketSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.PacketSeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.PacketSeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{
			AccountID: p.ID, Title: fmt.Sprintf("红包赛季 · 第%d名", p.Rank),
			Body:        fmt.Sprintf("%s 累计发出红包 %d 金币，请查收排名奖励。", month, -p.MS),
			Attachments: []store.MailAttachment{{Gold: c.PacketSeason[p.Rank-1]}},
		}
	})
	if err != nil {
		r.log.Error("packet season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
