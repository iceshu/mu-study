package game

import (
	"encoding/json"
	"fmt"
	"os"
	"slices"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

const quizSize = 5

type quizQuestion struct {
	Text    string
	Options []string
	Answer  int
}

type QuizConfig struct {
	Seconds, Gold, Exp int
	Questions          []quizQuestion
}

func (c *Content) loadQuiz(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	q := &c.Quiz
	if err := readYAML(path, q); err != nil {
		return err
	}
	if len(q.Questions) < quizSize || q.Seconds < 1 || q.Seconds > 60 || q.Gold < 1 || q.Gold > 100000 || q.Exp < 1 || q.Exp > 100000 {
		return fmt.Errorf("quiz.yaml: invalid rules")
	}
	seen := map[string]bool{}
	for i, r := range q.Questions {
		if r.Text == "" || seen[r.Text] || len(r.Options) != 4 || r.Answer < 1 || r.Answer > 4 {
			return fmt.Errorf("quiz.yaml: invalid question %d", i+1)
		}
		seen[r.Text] = true
		for j, s := range r.Options {
			if s == "" || slices.Contains(r.Options[:j], s) {
				return fmt.Errorf("quiz.yaml: invalid option at question %d", i+1)
			}
		}
	}
	return nil
}

// Beijing calendar days, advancing five slots at a time, including across New Year.
func (c QuizConfig) question(now time.Time, index int) quizQuestion {
	day := (now.Unix() + 8*3600) / 86400
	return c.Questions[(day*quizSize+int64(index))%int64(len(c.Questions))]
}

func quizProgress(p store.Quiz, now time.Time) store.Quiz {
	week := hallMonday(now).Format(time.DateOnly)
	if p.Week != week {
		p = store.Quiz{Week: week}
	}
	if day := dailyDate(now); p.Day != day {
		p = store.Quiz{Day: day, Week: week, Weekly: p.Weekly}
	}
	return p
}

func quizBoard(cands []rankCandidate, week string) []proto.RankEntry {
	var rows []rankCandidate
	for _, c := range cands {
		if c.Quiz.Week == week && c.Quiz.Weekly > 0 {
			c.Best = c.Quiz.Weekly
			rows = append(rows, c)
		}
	}
	top := buildTowerBoard(rows)
	return top[:min(5, len(top))]
}

type quizRequest struct {
	Action, Day   string
	Index, Choice int
}

func (c QuizConfig) remaining(p store.Quiz, now time.Time) int {
	return max(0, c.Seconds-int(max(int64(0), now.UnixMilli()-p.StartedMS)/1000))
}

func quizResetIn(now time.Time) int {
	t := now.In(shanghai)
	return 86400 - (t.Hour()*3600 + t.Minute()*60 + t.Second())
}

func quizBonus(streak int) int { return 10 * streak }

func (w *World) runQuiz(e *Entity, q quizRequest, now time.Time) string {
	c := w.content.Quiz
	if len(c.Questions) == 0 {
		return "答题暂未开放"
	}
	if q.Action == "info" {
		return ""
	}
	if e.Dead || w.instance || w.trades[e.ID] != nil {
		return "请先复活、退出副本或结束交易"
	}
	next := *e
	p := quizProgress(e.ach.Quiz, now)
	if q.Day != p.Day {
		return "日期已更新，请重新开始"
	}
	msg := ""
	leveled := false
	points := 0
	switch q.Action {
	case "start":
		if p.StartedMS != 0 || p.Answered != 0 {
			return "今日已开始"
		}
		p.StartedMS = now.UnixMilli()
	case "answer":
		if p.StartedMS == 0 || p.Answered >= quizSize || q.Index != p.Answered+1 || q.Choice < 1 || q.Choice > 4 {
			return msgBadPayload
		}
		r := c.question(now, p.Answered)
		if q.Choice == r.Answer {
			p.Correct++
			speed, bonus := c.remaining(p, now), quizBonus(p.Streak)
			p.Streak++
			points = 100 + speed + bonus
			p.Score += points
			p.Weekly += points
			msg = fmt.Sprintf("答对了！第%d题 +%d 分  ·  基础 100 + 速答 %d + 连对 %d", q.Index, points, speed, bonus)
		} else {
			p.Streak = 0
			msg = fmt.Sprintf("答错了！第%d题选了 %c  ·  正解 %c %s  ·  连对清零", q.Index, 'A'+q.Choice-1, 'A'+r.Answer-1, r.Options[r.Answer-1])
		}
		p.Answered++
		p.StartedMS = now.UnixMilli()
	case "claim":
		if p.Answered != quizSize || p.Claimed {
			return "未完成或已领取"
		}
		gold := c.Gold + p.Score
		balance, ok := addGold(e.Gold, gold)
		if !ok {
			return "金币已达上限"
		}
		next.Gold = balance
		next.ach.Earned += gold
		leveled = w.applyExp(&next, c.Exp+p.Score)
		p.Claimed = true
		msg = "奖励已领取"
	default:
		return msgBadPayload
	}
	next.ach.Quiz = p
	if err := w.persistQuiz(&next, now, points); err != nil {
		return "保存失败，请重试"
	}
	*e = next
	if q.Action == "claim" {
		w.sendExpGain(e, leveled)
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	}
	return msg
}

func (w *World) onQuiz(s *net.Session, f proto.Frame) {
	var q quizRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		q = quizRequest{}
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil || w.content == nil {
			return
		}
		now := time.Now()
		if q.Action == "season" {
			board := w.countSeasonBoard(store.QuizSeason, w.content.QuizSeason, e.AccountID, now)
			w.send(e, proto.CmdS2CQuiz, f.Seq, map[string]any{"season": board})
			return
		}
		msg := w.runQuiz(e, q, now)
		p := quizProgress(e.ach.Quiz, now)
		c := w.content.Quiz
		state := map[string]any{
			"day": p.Day, "index": p.Answered + 1, "correct": p.Correct,
			"score": p.Score, "streak": p.Streak, "weekly": p.Weekly,
			"claimed": p.Claimed, "gold": c.Gold + p.Score, "exp": c.Exp + p.Score,
			"seconds": c.Seconds, "msg": msg, "resetIn": quizResetIn(now),
		}
		if len(c.Questions) > 0 && p.StartedMS != 0 && p.Answered < quizSize {
			r := c.question(now, p.Answered)
			state["text"] = r.Text
			state["options"] = r.Options
			state["left"] = c.remaining(p, now)
			state["streakBonus"] = quizBonus(p.Streak)
		}
		if w.realm != nil && w.realm.ranks != nil {
			b := w.realm.ranks
			b.mu.RLock()
			if b.quizWeek == p.Week && len(b.quiz) > 0 {
				state["board"] = b.quiz
			}
			b.mu.RUnlock()
		}
		w.send(e, proto.CmdS2CQuiz, f.Seq, state)
	})
}
