package game

import (
	"fmt"
	"mirserver/internal/store"
	"time"
)

type RaceSeasonConfig struct {
	Points []int `json:"points"`
	Tiers  []struct {
		Need int `json:"need"`
		Gold int `json:"gold"`
	} `json:"tiers"`
}

func (c *Content) loadRaceSeason(path string) error {
	s := &c.RaceSeason
	if err := readYAML(path, s); err != nil {
		return err
	}
	p := s.Points
	if len(p) != 3 || p[0] > 100 || p[0] <= p[1] || p[1] <= p[2] || p[2] < 1 || len(s.Tiers) != 3 {
		return fmt.Errorf("raceseason.yaml: expected descending medal points and three tiers")
	}
	need, gold := 0, 0
	for _, t := range s.Tiers {
		if t.Need <= need || t.Need > 9999 || t.Gold <= gold || t.Gold > 10000000 {
			return fmt.Errorf("raceseason.yaml: invalid reward progression")
		}
		need, gold = t.Need, t.Gold
	}
	return nil
}
func raceMonth(now time.Time) string { return now.In(shanghai).Format("2006-01") }
func (c *Content) seasonPoints(ms int) int {
	if ms > 0 && len(c.RaceSeason.Points) == 3 {
		for i, t := range c.Race.Tiers {
			if ms <= t.MS {
				return c.RaceSeason.Points[i]
			}
		}
	}
	return 0
}
func (w *World) raceSeasonState(e *Entity, now time.Time) map[string]any {
	db, ok := w.players.(*store.SQLiteStore)
	if !ok || e.AccountID == 0 || len(w.content.RaceSeason.Tiers) == 0 {
		return nil
	}
	month := raceMonth(now)
	score, err := db.RacePoints(month, e.AccountID)
	if err != nil {
		return nil
	}
	return map[string]any{"month": month, "score": score, "rules": w.content.RaceSeason}
}
func (c RaceSeasonConfig) award(month string, id int64, points int) *store.MailDraft {
	for i := len(c.Tiers) - 1; i >= 0; i-- {
		t := c.Tiers[i]
		if points >= t.Need {
			return &store.MailDraft{AccountID: id, Title: month + " 竞速赛季", Body: fmt.Sprintf("本月累计 %d 分，获得第 %d 档奖励。", points, i+1), Attachments: []store.MailAttachment{{Gold: t.Gold}}}
		}
	}
	return nil
}
func (r *Realm) settleRaceSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.RaceSeason.Tiers) == 0 {
		return
	}
	sent, err := db.SettleRaceSeason(raceMonth(now), c.RaceSeason.award)
	if err != nil {
		r.log.Error("race season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
