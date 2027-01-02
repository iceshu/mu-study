package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/store"
)

func (c *Content) loadArenaSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var a struct{ Gold []int }
	if err := readYAML(path, &a); err != nil {
		return err
	}
	if !validSpeedGold(a.Gold) || c.Arena.Band == 0 {
		return fmt.Errorf("arenaseason.yaml: expected arena and three descending gold awards 1..1000000")
	}
	c.ArenaSeason = a.Gold
	return nil
}

type arenaPlace struct {
	Name   string `json:"name"`
	Rank   int    `json:"rank"`
	Points int64  `json:"points"`
}

func (w *World) arenaSeasonBoard(id int64, now time.Time) map[string]any {
	db, ok := w.players.(*store.SQLiteStore)
	if !ok || len(w.content.ArenaSeason) == 0 {
		return map[string]any{"msg": "竞技赛季暂未开放"}
	}
	month := ladderSeason(now)
	rows, err := db.RushBoard(store.ArenaSeason, month, id)
	if err != nil {
		return map[string]any{"msg": "暂时无法查询，请重试"}
	}
	top := []arenaPlace{}
	var me arenaPlace
	for _, p := range rows {
		place := arenaPlace{p.Name, p.Rank, -p.MS}
		if place.Points <= 0 {
			place.Rank = 0
		} else if place.Rank <= 3 {
			top = append(top, place)
		}
		if p.ID == id {
			me = place
		}
	}
	local := now.In(shanghai)
	end := time.Date(local.Year(), local.Month()+1, 1, 0, 0, 0, 0, shanghai)
	return map[string]any{"month": month, "gold": w.content.ArenaSeason, "top": top, "me": me,
		"serverNow": now.Unix(), "until": end.Unix()}
}

func (r *Realm) settleArenaSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if ok {
		if sent, err := db.SettleTrio(ladderSeason(now), trioReward); err != nil {
			r.log.Error("trio settlement", "err", err)
		} else {
			r.notifyMails(sent)
		}
	}
	if !ok || c == nil || len(c.ArenaSeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.ArenaSeason, ladderSeason(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{AccountID: p.ID, Title: fmt.Sprintf("竞技赛季 · 第%d名", p.Rank), Body: fmt.Sprintf("%s 主动挑战净积分 %d，请查收排名奖励。", month, -p.MS), Attachments: []store.MailAttachment{{Gold: c.ArenaSeason[p.Rank-1]}}}
	})
	if err != nil {
		r.log.Error("arena season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
