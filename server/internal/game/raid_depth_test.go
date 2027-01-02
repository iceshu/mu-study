package game

import (
	"mirserver/internal/proto"
	"testing"
	"time"
)

func TestRaidComposition(t *testing.T) {
	var team []*Entity
	for i, class := range []int{1, 3, 2, 8, 4, 6, 5, 7, 2, 2, 2} {
		team = append(team, &Entity{AccountID: int64(i + 1), Class: class})
	}
	for n := 3; n <= 11; n++ {
		if (validateRaid(team[:n]) == "") != (n >= 4 && n <= 10) {
			t.Fatal(n)
		}
	}
	for _, bad := range [][]int{{1, 4, 3, 6}, {2, 3, 2, 7}, {4, 7, 2, 8}, {1, 3, 2, 99}, {1, 4, 1, 3, 2}, {3, 3, 6, 1, 2}} {
		for i, class := range bad {
			team[i].Class = class
		}
		if validateRaid(team[:len(bad)]) == "" {
			t.Fatal(bad)
		}
	}
	team[0].Class = 1
	team[2].Class = 2
	team[3] = team[2]
	if validateRaid(team[:4]) == "" {
		t.Fatal("duplicate")
	}
}
func TestRaidCouncilVotes(t *testing.T) {
	now := time.Unix(100, 0)
	c := raidCouncil{check: 4, clear: now, until: now.Add(time.Second), ids: []int64{1, 2}, votes: map[int64]proto.CouncilRoll{1: {}, 2: {}}}
	q := proto.DungeonRequest{Check: 4, Action: "roll"}
	if c.vote(3, q, now) || c.vote(1, proto.DungeonRequest{Check: 3, Action: "roll"}, now) || c.vote(1, q, c.until) || c.vote(1, proto.DungeonRequest{Check: 4, Action: "win"}, now) {
		t.Fatal("invalid vote accepted")
	}
	if !c.vote(2, q, now) || c.vote(2, q, now) || c.resolve(now) {
		t.Fatal("duplicate or premature")
	}
	roll := c.votes[2].Roll
	if roll < 1 || roll > 100 {
		t.Fatal(roll)
	}
	c.votes[1] = c.votes[2]
	if !c.resolve(now) || c.winner != 1 {
		t.Fatal("tie")
	}
	c.votes[1], c.votes[2] = proto.CouncilRoll{}, proto.CouncilRoll{}
	q.Action = "pass"
	if !c.vote(1, q, now) || !c.resolve(c.until) || c.winner != 0 {
		t.Fatal("pass")
	}
}
