package game

import (
	"fmt"
	"math"
	"os"
	"time"

	"mirserver/internal/store"
)

func (c *Content) loadRealmSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var a struct{ Gold []int }
	if err := readYAML(path, &a); err != nil {
		return err
	}
	if !validSpeedGold(a.Gold) || len(c.Secret.Tiers) == 0 {
		return fmt.Errorf("realmseason.yaml: expected realm and three descending gold awards 1..1000000")
	}
	c.RealmSeason = a.Gold
	return nil
}

// The shared ledger keeps the smallest positive value. Keep this encoding
// stable across changes to the tier count, including unsettled seasons.
const realmScoreBase = math.MaxInt64

func (w *World) recordRealmSeason(id int64, tier int, now time.Time) {
	db, ok := w.players.(*store.SQLiteStore)
	if !ok || id == 0 || tier < 1 || tier > len(w.content.Secret.Tiers) || len(w.content.RealmSeason) == 0 {
		return
	}
	if err := db.RecordRush(store.RealmSeason, raceMonth(now), realmScoreBase-int64(tier), id); err != nil {
		w.log.Error("record realm season", "err", err)
	}
}

type realmPlace struct {
	Name string `json:"name"`
	Rank int    `json:"rank"`
	Tier int    `json:"tier"`
}

func (w *World) realmSeasonBoard(id int64, now time.Time) map[string]any {
	db, ok := w.players.(*store.SQLiteStore)
	if !ok || len(w.content.RealmSeason) == 0 {
		return nil
	}
	month := raceMonth(now)
	rows, err := db.RushBoard(store.RealmSeason, month, id)
	if err != nil {
		return map[string]any{"msg": "暂时无法查询，请重试"}
	}
	top := []realmPlace{}
	var me realmPlace
	for _, p := range rows {
		place := realmPlace{p.Name, p.Rank, int(realmScoreBase - p.MS)}
		if p.Rank <= 3 {
			top = append(top, place)
		}
		if p.ID == id {
			me = place
		}
	}
	return map[string]any{"month": month, "gold": w.content.RealmSeason, "top": top, "me": me}
}

func (r *Realm) settleRealmSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.RealmSeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.RealmSeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{AccountID: p.ID, Title: fmt.Sprintf("秘境赛季 · 第%d名", p.Rank), Body: fmt.Sprintf("%s 最高通关第 %d 层，请查收排名奖励。", month, realmScoreBase-p.MS), Attachments: []store.MailAttachment{{Gold: c.RealmSeason[p.Rank-1]}}}
	})
	if err != nil {
		r.log.Error("realm season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
