package game

import (
	"strings"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestQuizRotation(t *testing.T) {
	c := loadTestContent(t).Quiz
	now := time.Date(2026, 3, 1, 23, 59, 59, 0, shanghai)
	if quizResetIn(now.UTC()) != 1 || quizResetIn(now.Add(time.Second)) != 86400 {
		t.Fatal("expected midnight reset in Beijing")
	}
	seen := map[string]bool{}
	for i := 0; i < quizSize; i++ {
		r := c.question(now, i)
		if seen[r.Text] || c.question(now.Add(-time.Hour), i).Text != r.Text {
			t.Fatal("duplicate or unstable question")
		}
		seen[r.Text] = true
	}
	if c.question(now.Add(time.Second), 0).Text == c.question(now, 0).Text {
		t.Fatal("no daily rotation")
	}
	p := quizProgress(store.Quiz{}, now)
	p.Score = 100
	p.Weekly = 200
	p.Claimed = true
	if q := quizProgress(p, now.Add(time.Second)); q.Weekly != 0 || q.Score != 0 || q.Claimed {
		t.Fatal(q)
	}
}

func TestQuizScoreStreakClaim(t *testing.T) {
	w := &World{content: loadTestContent(t), rnd: alwaysLow}
	e := &Entity{Kind: "player", Level: 80}
	now := time.Date(2026, 3, 3, 12, 0, 0, 0, shanghai)
	q := quizRequest{Action: "start", Day: dailyDate(now)}
	w.runQuiz(e, q, now)
	now = now.Add(3 * time.Second)
	w.runQuiz(e, q, now)
	q.Action = "claim"
	w.runQuiz(e, q, now)
	if e.Gold != 0 || e.ach.Quiz.Claimed {
		t.Fatal("early claim")
	}
	q.Action = "answer"
	for i, want := range []int{112, 237, 237, 337, 462} {
		if i == 3 {
			now = now.Add(time.Minute)
		}
		q.Index = i + 1
		r := w.content.Quiz.question(now, i)
		q.Choice = r.Answer
		if i == 2 {
			q.Choice = q.Choice%4 + 1
		}
		msg := w.runQuiz(e, q, now)
		if i == 1 && !strings.Contains(msg, "第2题 +125 分  ·  基础 100 + 速答 15 + 连对 10") ||
			i == 2 && (!strings.Contains(msg, r.Options[r.Answer-1]) || !strings.Contains(msg, "连对清零")) ||
			i == 3 && !strings.Contains(msg, "速答 0 + 连对 0") {
			t.Fatal(msg)
		}
		w.runQuiz(e, q, now)
		p := e.ach.Quiz
		if p.Answered != i+1 || p.Score != want || p.Weekly != want || p.Streak != []int{1, 2, 0, 1, 2}[i] {
			t.Fatal(i, p)
		}
	}
	q.Action = "claim"
	e.AccountID = 42
	w.players = failingBagStore{store.NewMemory()}
	w.runQuiz(e, q, now)
	if e.ach.Quiz.Claimed || e.Gold != 0 || e.Exp != 0 {
		t.Fatal("failed save published reward")
	}
	w.players = store.NewMemory()
	w.runQuiz(e, q, now)
	w.runQuiz(e, q, now)
	if !e.ach.Quiz.Claimed || e.Gold != 962 || e.Exp != 712 {
		t.Fatal(e.ach.Quiz, e.Gold, e.Exp)
	}
	tomorrow := now.AddDate(0, 0, 1)
	w.runQuiz(e, q, tomorrow)
	p := quizProgress(e.ach.Quiz, tomorrow)
	if p.Weekly != 462 || p.Answered != 0 || p.Claimed || e.Gold != 962 {
		t.Fatal(p)
	}
	board := quizBoard([]rankCandidate{{Quiz: p, Name: "A"}, {Quiz: store.Quiz{Week: "old", Weekly: 999}}, {Quiz: store.Quiz{Week: p.Week, Weekly: 500}, Name: "B"}}, p.Week)
	if len(board) != 2 || board[0].Name != "B" || board[1].Best != 462 {
		t.Fatal(board)
	}
}
