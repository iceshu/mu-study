package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/store"
)

type FishContestConfig struct {
	Minutes int
	Gold    []int
}

func (c *Content) loadFishContest(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	f := &c.FishContest
	if err := readYAML(path, f); err != nil {
		return err
	}
	g := f.Gold
	if f.Minutes < 1 || f.Minutes > 59 || len(g) != 3 || g[0] > 1000000 || g[0] < g[1] || g[1] < g[2] || g[2] < 1 {
		return fmt.Errorf("fishcontest.yaml: expected 1–59 minutes and three descending gold amounts (1–1000000)")
	}
	return nil
}

// Returns the active bucket (zero outside the window) and next transition.
func (c FishContestConfig) window(now time.Time) (int64, int64) {
	start := now.Truncate(time.Hour)
	end := start.Add(time.Duration(c.Minutes) * time.Minute)
	if now.Before(end) {
		return end.Unix(), end.Unix() - now.Unix()
	}
	return 0, start.Add(time.Hour).Unix() - now.Unix()
}

func (w *World) fishContest(id int64, now time.Time) map[string]any {
	c := w.content.FishContest
	db, ok := w.players.(*store.SQLiteStore)
	if !ok || c.Minutes == 0 {
		return nil
	}
	end, left := c.window(now)
	top := []store.FishPlace{}
	var me store.FishPlace
	if end != 0 {
		rows, err := db.FishPlaces(end, id)
		if err != nil {
			w.log.Error("fish contest board", "err", err)
			return nil
		}
		for _, p := range rows {
			if p.Rank <= 3 {
				top = append(top, p)
			}
			if p.ID == id {
				me = p
			}
		}
	}
	return map[string]any{"active": end != 0, "remaining": left, "minutes": c.Minutes, "gold": c.Gold, "top": top, "me": me}
}

func (r *Realm) settleFish(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || c.FishContest.Minutes == 0 {
		return
	}
	sent, err := db.SettleFish(now.Unix(), func(end int64, p store.FishPlace) store.MailDraft {
		hour := time.Unix(end, 0).In(shanghai).Truncate(time.Hour).Format("01-02 15:04")
		return store.MailDraft{
			AccountID:   p.ID,
			Title:       fmt.Sprintf("钓鱼大赛 · 第%d名", p.Rank),
			Body:        fmt.Sprintf("%s 场，单尾最重 %d g，请查收排名奖励。", hour, p.Grams),
			Attachments: []store.MailAttachment{{Gold: c.FishContest.Gold[p.Rank-1]}},
		}
	})
	if err != nil {
		r.log.Error("fish contest settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
