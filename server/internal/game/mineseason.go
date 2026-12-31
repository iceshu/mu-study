package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/store"
)

type minePlace struct {
	ID   int64  `json:"-"`
	Name string `json:"name"`
	Rank int    `json:"rank"`
	Ore  int    `json:"ore"`
}

func (c *Content) loadMineSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var a struct{ Gold []int }
	if err := readYAML(path, &a); err != nil {
		return err
	}
	if !validSpeedGold(a.Gold) || c.Mining.Cap == 0 {
		return fmt.Errorf("mineseason.yaml: expected mining and three descending gold awards 1..1000000")
	}
	c.MineSeason = a.Gold
	return nil
}

func (w *World) mineSeasonBoard(id int64, now time.Time) map[string]any {
	db, ok := w.players.(*store.SQLiteStore)
	if !ok || len(w.content.MineSeason) == 0 {
		return nil
	}
	month := raceMonth(now)
	rows, err := db.RushBoard(store.MineSeason, month, id)
	if err != nil {
		return map[string]any{"msg": "赛季榜查询失败，请刷新"}
	}
	top := []minePlace{}
	var me minePlace
	for _, p := range rows {
		place := minePlace{ID: p.ID, Name: p.Name, Rank: p.Rank, Ore: -int(p.MS)}
		if p.Rank <= 3 {
			top = append(top, place)
		}
		if p.ID == id {
			me = place
		}
	}
	return map[string]any{"month": month, "gold": w.content.MineSeason, "top": top, "me": me}
}

func (r *Realm) settleMineSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.MineSeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.MineSeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{AccountID: p.ID, Title: fmt.Sprintf("挖矿赛季 · 第%d名", p.Rank), Body: fmt.Sprintf("%s 累计采集 %d 份矿料，请查收排名奖励。", month, -p.MS), Attachments: []store.MailAttachment{{Gold: c.MineSeason[p.Rank-1]}}}
	})
	if err != nil {
		r.log.Error("mine season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
