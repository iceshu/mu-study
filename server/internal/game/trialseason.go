package game

import (
	"fmt"
	"math"
	"os"
	"time"

	"mirserver/internal/store"
)

func (c *Content) loadTrialSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var a struct{ Gold []int }
	if err := readYAML(path, &a); err != nil {
		return err
	}
	if !validSpeedGold(a.Gold) || c.Trial.Count == 0 {
		return fmt.Errorf("trialseason.yaml: expected trial and three descending gold awards 1..1000000")
	}
	c.TrialSeason = a.Gold
	return nil
}

// The shared ledger keeps the smallest positive value. Keep this encoding
// stable across changes to the reward cap, including unsettled seasons.
const trialScoreBase = math.MaxInt64

func (w *World) recordTrialSeason(id int64, wave int, now time.Time) {
	db, ok := w.players.(*store.SQLiteStore)
	if !ok || id == 0 || wave < 1 || len(w.content.TrialSeason) == 0 {
		return
	}
	if err := db.RecordRush(store.TrialSeason, raceMonth(now), trialScoreBase-int64(wave), id); err != nil {
		w.log.Error("record trial season", "err", err)
	}
}

type trialPlace struct {
	Name string `json:"name"`
	Rank int    `json:"rank"`
	Wave int    `json:"wave"`
}

func (w *World) trialSeasonBoard(id int64, now time.Time) map[string]any {
	db, ok := w.players.(*store.SQLiteStore)
	if !ok || len(w.content.TrialSeason) == 0 {
		return nil
	}
	month := raceMonth(now)
	rows, err := db.RushBoard(store.TrialSeason, month, id)
	if err != nil {
		return map[string]any{"msg": "暂时无法查询，请重试"}
	}
	top := []trialPlace{}
	var me trialPlace
	for _, p := range rows {
		place := trialPlace{p.Name, p.Rank, int(trialScoreBase - p.MS)}
		if p.Rank <= 3 {
			top = append(top, place)
		}
		if p.ID == id {
			me = place
		}
	}
	return map[string]any{"month": month, "gold": w.content.TrialSeason, "top": top, "me": me}
}

func (r *Realm) settleTrialSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.TrialSeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.TrialSeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{AccountID: p.ID, Title: fmt.Sprintf("试炼赛季 · 第%d名", p.Rank), Body: fmt.Sprintf("%s 最高通关第 %d 波，请查收排名奖励。", month, trialScoreBase-p.MS), Attachments: []store.MailAttachment{{Gold: c.TrialSeason[p.Rank-1]}}}
	})
	if err != nil {
		r.log.Error("trial season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
