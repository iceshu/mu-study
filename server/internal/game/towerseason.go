package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/store"
)

func (c *Content) loadTowerSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var a struct{ Gold []int }
	if err := readYAML(path, &a); err != nil {
		return err
	}
	if !validSpeedGold(a.Gold) || len(c.Tower.Bands) == 0 {
		return fmt.Errorf("towerseason.yaml: expected tower and three descending gold awards 1..1000000")
	}
	c.TowerSeason = a.Gold
	return nil
}

// The shared ledger keeps the smallest positive value. Keep this encoding
// stable across changes to the tower cap, including unsettled seasons.
const towerScoreBase = 10001

func (w *World) recordTowerSeason(id int64, floor int, now time.Time) {
	db, ok := w.players.(*store.SQLiteStore)
	if !ok || id == 0 || floor < 1 || floor > towerTop || len(w.content.TowerSeason) == 0 {
		return
	}
	if err := db.RecordRush(store.TowerSeason, raceMonth(now), int64(towerScoreBase-floor), id); err != nil {
		w.log.Error("record tower season", "err", err)
	}
}

type towerPlace struct {
	Name  string `json:"name"`
	Rank  int    `json:"rank"`
	Floor int    `json:"floor"`
}

func (w *World) towerSeasonBoard(id int64, now time.Time) map[string]any {
	db, ok := w.players.(*store.SQLiteStore)
	if !ok || len(w.content.TowerSeason) == 0 {
		return map[string]any{"msg": "万魔塔赛季暂未开放"}
	}
	month := raceMonth(now)
	rows, err := db.RushBoard(store.TowerSeason, month, id)
	if err != nil {
		return map[string]any{"msg": "暂时无法查询，请重试"}
	}
	top := []towerPlace{}
	var me towerPlace
	for _, p := range rows {
		place := towerPlace{p.Name, p.Rank, towerScoreBase - int(p.MS)}
		if p.Rank <= 3 {
			top = append(top, place)
		}
		if p.ID == id {
			me = place
		}
	}
	return map[string]any{"month": month, "gold": w.content.TowerSeason, "top": top, "me": me}
}

func (r *Realm) settleTowerSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.TowerSeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.TowerSeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{AccountID: p.ID, Title: fmt.Sprintf("万魔塔赛季 · 第%d名", p.Rank), Body: fmt.Sprintf("%s 最高通关第 %d 层，请查收排名奖励。", month, towerScoreBase-p.MS), Attachments: []store.MailAttachment{{Gold: c.TowerSeason[p.Rank-1]}}}
	})
	if err != nil {
		r.log.Error("tower season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
