package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/store"
)

func (c *Content) loadQuizSeason(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg struct{ Gold []int }
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if !validSpeedGold(cfg.Gold) || len(c.Quiz.Questions) == 0 {
		return fmt.Errorf("quizseason.yaml: expected quiz and three descending gold awards 1..1000000")
	}
	c.QuizSeason = cfg.Gold
	return nil
}

func (w *World) persistQuiz(e *Entity, now time.Time, points int) error {
	db, ok := w.players.(*store.SQLiteStore)
	if !ok || e.AccountID == 0 || points == 0 || len(w.content.QuizSeason) == 0 {
		return w.persistBag(e)
	}
	if err := db.SaveQuiz(w.snapshotPlayer(e), raceMonth(now), points); err != nil {
		return err
	}
	e.dirty = true
	return nil
}

func (r *Realm) settleQuizSeason(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.QuizSeason) == 0 {
		return
	}
	sent, err := db.SettleRush(store.QuizSeason, raceMonth(now), func(month string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{
			AccountID: p.ID, Title: fmt.Sprintf("答题赛季 · 第%d名", p.Rank),
			Body:        fmt.Sprintf("%s 累计答题得分 %d 分，请查收排名奖励。", month, -p.MS),
			Attachments: []store.MailAttachment{{Gold: c.QuizSeason[p.Rank-1]}},
		}
	})
	if err != nil {
		r.log.Error("quiz season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
