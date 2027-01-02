package game

import (
	"mirserver/internal/proto"
	"strings"
	"testing"
	"time"
)

func TestOutpostGarrison(t *testing.T) {
	now := time.Now()
	a := guildWar{start: now, cfg: GuildWarConfig{Radius: 3, Capture: 2, Hold: 2}, score: map[int64]int{}}
	p := &Entity{AccountID: 1, warGuild: 1, X: 43, Y: 32}
	q := &Entity{AccountID: 2, warGuild: 2, X: 40, Y: 32}
	tick := func(players ...*Entity) { a.advanceOutpost(players, now, true); now = now.Add(time.Second) }
	tick(p)
	tick(p, q)
	if !a.point.Contested || a.point.Progress != 0 {
		t.Fatal(a.point)
	}
	q.Dead = true
	tick(p, q)
	tick(p, q)
	snapshot := a.outpostSnapshot()
	tick()
	q.Dead = false
	tick(p, q)
	if !snapshot.Guarded || a.point.Guarded || a.score[1] != 4 || p.honor.Balance != 5 || q.honor.Balance != 0 {
		t.Fatal(a.point, a.score)
	}
	tick(q)
	tick(q)
	tick(p)
	tick(p)
	if a.point.Owner != 1 || a.score[2] != 4 || p.honor.Balance != 5 || q.honor.Balance != 5 {
		t.Fatal(a.point, a.score)
	}
	now = a.start.Add(time.Minute)
	tick(p)
	if a.point.Owner != 0 || a.point.Y != 48 {
		t.Fatal(a.point)
	}
	p.Y = 48
	tick(p)
	tick(p)
	if p.honor.Balance != 10 || a.pointHonor[1] != 10 {
		t.Fatal(p.honor)
	}
}

func TestWarRunAnnouncements(t *testing.T) {
	var b battlefront
	p := &Entity{AccountID: 1, Name: "A"}
	q := &Entity{Name: "B"}
	for i := 2; i <= 11; i++ {
		q.AccountID = int64(i)
		text := b.recordRun(p, q)
		if strings.Contains(text, "连杀") != (i == 4 || i == 6 || i == 11) || b.recordRun(p, q) != "" {
			t.Fatal(i, text)
		}
	}
	if !strings.Contains(b.recordRun(q, p), "终结了 A 的 10 连杀") || len(b.runs[1]) != 0 {
		t.Fatal(b.runs)
	}
}

func TestHonorBundles(t *testing.T) {
	w, e := salvageFixture(t)
	now := time.Now()
	buy := func() proto.HonorState { return w.tryHonor(e, proto.HonorReq{Action: "buy", ID: 205}, now) }
	e.gainHonor(799)
	if buy().OK || e.honor.Balance != 799 {
		t.Fatal("rank bypass")
	}
	e.gainHonor(1)
	if v := buy(); !v.OK || v.Offers[3].Left != 1 || e.Inv[0].Count != 3 || e.honor.Balance != 720 {
		t.Fatal(v)
	}
	if !buy().OK || buy().OK || e.Inv[0].Count != 6 {
		t.Fatal(e.honor)
	}
}
