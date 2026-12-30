package game

import (
	"testing"
	"time"

	"mirserver/internal/proto"
)

func TestMonthSigninCumulative(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	e := &Entity{Kind: "player"}
	now := time.Date(2026, 12, 1, 0, 0, 0, 0, shanghai)
	claim := func(kind string, id int) bool {
		return w.claimDaily(e, proto.DailyClaim{Date: dailyDate(now), Kind: kind, ID: id}, now).OK
	}
	for n := 1; n <= 28; n++ {
		if n == 5 {
			now = now.AddDate(0, 0, 3) // Break the streak without losing monthly progress.
		}
		s := w.dailyState(e, now)
		if s.MonthSignin == nil || s.MonthSignin.Days != n-1 || (n == 5 && s.Day != 1) {
			t.Fatal(n, s)
		}
		if claim("monthsignin", ((n+6)/7)*7) || !claim("signin", s.Day) || claim("signin", s.Day) {
			t.Fatal(n, e.daily)
		}
		s = w.dailyState(e, now)
		if s.MonthSignin.Days != n || s.Claimable != (n%7 == 0) {
			t.Fatal(n, s)
		}
		if n%7 == 0 {
			before := e.Gold
			e.Gold = int(^uint(0) >> 1)
			if claim("monthsignin", n) {
				t.Fatal("overflow")
			}
			e.Gold = before
			if claim("monthsignin", n-1) || !claim("monthsignin", n) || claim("monthsignin", n) {
				t.Fatal("invalid milestone eligibility", n)
			}
			if e.Gold-before != s.MonthSignin.Milestones[n/7-1].Gold || w.dailyState(e, now).Claimable {
				t.Fatal(n, e.ach.MonthSignin)
			}
		}
		now = now.AddDate(0, 0, 1)
	}
	if w.dailyState(e, now.UTC().Add(-time.Second)).MonthSignin.Days != 28 {
		t.Fatal("early rollover")
	}
	m := w.dailyState(e, now.UTC()).MonthSignin
	if m.Month != "2027-01" || m.Days != 0 || m.Milestones[0].Claimed || claim("monthsignin", 7) {
		t.Fatal(m)
	}
}
