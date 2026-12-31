package game

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestQuizSeason(t *testing.T) {
	b, reopen := friendFixture(t, 4)
	c := loadTestContent(t)
	w := newWorld("newbie", loadNewbie(t), nil, discardLog(), new(atomic.Int64))
	w.players, w.content = b.db, c

	next := time.Date(2027, 1, 1, 0, 0, 0, 0, shanghai).UTC()
	now := next.Add(-time.Nanosecond)
	var players [4]*Entity
	boardAt := func(at time.Time) map[string]any {
		return w.countSeasonBoard(store.QuizSeason, c.QuizSeason, players[3].AccountID, at)
	}
	act := func(e *Entity, at time.Time) {
		t.Helper()
		day := dailyDate(at)
		p := quizProgress(e.ach.Quiz, at)
		if p.StartedMS == 0 {
			if msg := w.runQuiz(e, quizRequest{Action: "start", Day: day}, at); msg != "" {
				t.Fatal(msg)
			}
		}
		q := quizRequest{Action: "answer", Day: day, Index: p.Answered + 1, Choice: c.Quiz.question(at, p.Answered).Answer}
		if msg := w.runQuiz(e, q, at); !strings.HasPrefix(msg, "答对了") {
			t.Fatal(msg)
		}
		if msg := w.runQuiz(e, q, at); msg != msgBadPayload {
			t.Fatal("replay accepted", msg)
		}
	}
	for i, n := range []int{2, 3, 2, 1} {
		e := &Entity{AccountID: int64(i + 1), Name: fmt.Sprintf("user%d", i+1), Class: 1, Level: 80, Gold: 50000}
		players[i] = e
		for j := 0; j < n; j++ {
			if j == 0 {
				act(e, now.Add(-24*time.Hour))
			} else {
				act(e, now)
			}
		}
	}
	b = reopen()
	w.players = b.db
	board := boardAt(now)
	top := board["top"].([]craftPlace)
	if board["month"] != "2026-12" || len(top) != 3 || top[0].Name != "user2" || top[0].Count != 355 || top[1].Name != "user1" || top[1].Count != 230 || board["me"].(craftPlace).Rank != 4 {
		t.Fatal(board)
	}
	act(players[3], next)
	// Wrong answers and the daily payout must not add the score again.
	for i := 1; i < quizSize; i++ {
		wrong := c.Quiz.question(next, i).Answer%4 + 1
		q := quizRequest{Action: "answer", Day: dailyDate(next), Index: i + 1, Choice: wrong}
		if msg := w.runQuiz(players[3], q, next); !strings.HasPrefix(msg, "答错了") {
			t.Fatal(msg)
		}
	}
	if msg := w.runQuiz(players[3], quizRequest{Action: "claim", Day: dailyDate(next)}, next); msg != "奖励已领取" {
		t.Fatal(msg)
	}
	r := &Realm{players: b.db, content: c, log: discardLog()}
	r.settleQuizSeason(next)
	act(players[3], now)
	r.settleQuizSeason(next.Add(time.Hour))
	for i, gold := range []int{60000, 100000, 30000, 0} {
		mails, err := b.db.ListMails(context.Background(), int64(i+1), 10)
		if err != nil {
			t.Fatal(err)
		}
		if gold == 0 && len(mails) == 0 {
			continue
		}
		if len(mails) != 1 || len(mails[0].Attachments) != 1 || mails[0].Attachments[0].Gold != gold {
			t.Fatal(i, mails)
		}
	}
	if boardAt(next)["me"].(craftPlace).Count != 115 || len(boardAt(now)["top"].([]craftPlace)) != 0 {
		t.Fatal("month isolation")
	}
}

func TestQuizSeasonConfig(t *testing.T) {
	c := loadTestContent(t)
	path := filepath.Join(t.TempDir(), "quizseason.yaml")
	optional := Content{Quiz: c.Quiz}
	if err := optional.loadQuizSeason(path); err != nil || len(optional.QuizSeason) != 0 {
		t.Fatal("missing config should disable season", err)
	}
	for _, bad := range []string{"[1,1]", "[1,2,1]", "[5,4,0]", "[1000001,2,1]"} {
		if err := os.WriteFile(path, []byte("gold: "+bad), 0600); err != nil {
			t.Fatal(err)
		}
		if c.loadQuizSeason(path) == nil {
			t.Fatal(bad)
		}
	}
}
