package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/store"
)

func (c *Content) loadCraftSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg struct{ Gold []int }
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if !validSpeedGold(cfg.Gold) || c.Craft.Levelup == 0 {
		return fmt.Errorf("craftseason.yaml: expected craft and three descending gold awards 1..1000000")
	}
	c.CraftSeason = cfg.Gold
	return nil
}

func (w *World) persistCraft(e *Entity, now time.Time) error {
	return w.persistCountSeason(e, now, store.CraftSeason, w.content.CraftSeason)
}

func (w *World) persistCountSeason(e *Entity, now time.Time, event store.SpeedEvent, awards []int) error {
	db, ok := w.players.(*store.SQLiteStore)
	if !ok || e.AccountID == 0 || len(awards) == 0 {
		return w.persistBag(e)
	}
	// Empty week: monthly counts share the ledger without a weekly event.
	if err := db.SaveWeekly(w.snapshotPlayer(e), "", store.WeeklyScore{}, raceMonth(now), 0, 0, event); err != nil {
		return err
	}
	e.dirty = true
	return nil
}

type craftPlace struct {
	Name  string `json:"name"`
	Rank  int    `json:"rank"`
	Count int64  `json:"count"`
}

func (w *World) craftSeasonBoard(id int64, now time.Time) map[string]any {
	return w.countSeasonBoard(store.CraftSeason, w.content.CraftSeason, id, now)
}

func (w *World) countSeasonBoard(event store.SpeedEvent, gold []int, id int64, now time.Time) map[string]any {
	db, ok := w.players.(*store.SQLiteStore)
	if !ok || len(gold) == 0 {
		return nil
	}
	month := raceMonth(now)
	rows, err := db.RushBoard(event, month, id)
	if err != nil {
		return map[string]any{"msg": "赛季榜查询失败，请刷新"}
	}
	top := []craftPlace{}
	var me craftPlace
	for _, p := range rows {
		place := craftPlace{Name: p.Name, Rank: p.Rank, Count: -p.MS}
		if p.Rank <= 3 {
			top = append(top, place)
		}
		if p.ID == id {
			me = place
		}
	}
	return map[string]any{"month": month, "gold": gold, "top": top, "me": me}
}

func (r *Realm) settleCraftSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.CraftSeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.CraftSeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{
			AccountID: p.ID, Title: fmt.Sprintf("锻造赛季 · 第%d名", p.Rank),
			Body:        fmt.Sprintf("%s 累计打造 %d 次，请查收排名奖励。", month, -p.MS),
			Attachments: []store.MailAttachment{{Gold: c.CraftSeason[p.Rank-1]}},
		}
	})
	if err != nil {
		r.log.Error("craft season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
