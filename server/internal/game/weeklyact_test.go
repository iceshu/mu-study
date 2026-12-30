package game

import (
	"context"
	"testing"
	"time"

	"mirserver/internal/proto"
)

func TestWeeklyActMilestones(t *testing.T) {
	w, e, _, _, _ := marketFixture(t)
	db := w.realm.marketDB
	w.players = db
	e.Kind = "player"
	now := time.Date(2026, 12, 28, 0, 0, 0, 0, shanghai)
	claim := func(points int) bool {
		return w.claimDaily(e, proto.DailyClaim{Kind: "weeklyact", Date: dailyDate(now), ID: points}, now).OK
	}
	if claim(100) || claim(1) {
		t.Fatal("unearned mail")
	}
	for day := 1; day <= 5; day++ {
		s := w.dailyState(e, now)
		for _, task := range s.Tasks[:4] {
			e.daily.Counts[task.ID-1] = task.Target
			req := proto.DailyClaim{Kind: "task", ID: task.ID, Date: s.Date}
			if !w.stageDaily(e, req, now).OK || w.stageDaily(e, req, now).OK {
				t.Fatal("daily task", task)
			}
		}
		a := w.dailyState(e, now).WeeklyAct
		if a.Points != day*100 || a.Week != "2026-12-28" {
			t.Fatal(a)
		}
		if day%2 == 1 {
			if claim(a.Points+100) || !claim(a.Points) || claim(a.Points) {
				t.Fatal("threshold", a)
			}
			saved, err := db.LoadPlayer(context.Background(), e.AccountID)
			if err != nil || saved.Achievements.WeeklyAct != e.ach.WeeklyAct || !e.ach.WeeklyAct.Claimed[day/2] {
				t.Fatal(err, e.ach.WeeklyAct)
			}
		}
		now = now.AddDate(0, 0, 1)
	}
	mails, err := db.ListMails(context.Background(), e.AccountID, 10)
	if err != nil || len(mails) != 3 {
		t.Fatal(err, mails)
	}
	for i, m := range mails {
		if m.Attachments[0].Gold != []int{60000, 30000, 10000}[i] {
			t.Fatal(m)
		}
	}
	monday := time.Date(2027, 1, 3, 16, 0, 0, 0, time.UTC)
	if w.dailyState(e, monday.Add(-time.Second)).WeeklyAct.Points != 500 {
		t.Fatal("early reset")
	}
	a := w.dailyState(e, monday).WeeklyAct
	if a.Points != 0 || a.Week != "2027-01-04" || a.Milestones[0].Claimed {
		t.Fatal(a)
	}
}

func TestWeeklyActFailedMail(t *testing.T) {
	w, e, _, _, _ := marketFixture(t)
	w.players = w.realm.marketDB
	e.Kind = "player"
	now := time.Now()
	s := w.dailyState(e, now)
	e.ach.WeeklyAct.Points = 100
	w.realm.marketDB.Close()
	if w.claimDaily(e, proto.DailyClaim{Kind: "weeklyact", Date: s.Date, ID: 100}, now).OK || e.ach.WeeklyAct.Claimed[0] {
		t.Fatal("failed save consumed tier")
	}
}
