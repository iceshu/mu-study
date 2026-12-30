package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/store"
)

func (c *Content) loadFishSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var a struct{ Gold []int }
	if err := readYAML(path, &a); err != nil {
		return err
	}
	if !validSpeedGold(a.Gold) || c.Fishing.Cap == 0 {
		return fmt.Errorf("fishseason.yaml: expected fishing and three descending gold awards 1..1000000")
	}
	c.FishSeason = a.Gold
	return nil
}

func (w *World) fishSeasonBoard(id int64, now time.Time) map[string]any {
	db, ok := w.players.(*store.SQLiteStore)
	if !ok || len(w.content.FishSeason) == 0 {
		return nil
	}
	month := raceMonth(now)
	rows, err := db.RushBoard(store.FishSeason, month, id)
	if err != nil {
		return map[string]any{"msg": "赛季榜查询失败，请刷新"}
	}
	top := []store.FishPlace{}
	var me store.FishPlace
	for _, p := range rows {
		place := store.FishPlace{ID: p.ID, Name: p.Name, Rank: p.Rank, Grams: store.FishScoreBase - int(p.MS)}
		if p.Rank <= 3 {
			top = append(top, place)
		}
		if p.ID == id {
			me = place
		}
	}
	return map[string]any{"month": month, "gold": w.content.FishSeason, "top": top, "me": me}
}

func (r *Realm) settleFishSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.FishSeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.FishSeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{AccountID: p.ID, Title: fmt.Sprintf("钓鱼赛季 · 第%d名", p.Rank), Body: fmt.Sprintf("%s 最重单尾 %d 克，请查收排名奖励。", month, store.FishScoreBase-p.MS), Attachments: []store.MailAttachment{{Gold: c.FishSeason[p.Rank-1]}}}
	})
	if err != nil {
		r.log.Error("fish season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
