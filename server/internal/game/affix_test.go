package game

import (
	"testing"
	"time"

	"mirserver/internal/proto"
)

func TestAffixMondayRotation(t *testing.T) {
	var c Content
	if err := c.loadAffixes("../../configs/affix.yaml"); err != nil {
		t.Fatal(err)
	}
	monday := time.Date(2026, 1, 4, 16, 0, 0, 0, time.UTC)
	for i := -1; i <= len(c.affixes); i++ {
		start := monday.AddDate(0, 0, i*7)
		want := c.affixes[(i+len(c.affixes))%len(c.affixes)]
		if c.weeklyAffix(start) != want || c.weeklyAffix(start.Add(7*24*time.Hour-time.Nanosecond)) != want {
			t.Fatalf("wrong rotation at %s", start)
		}
	}
}

func TestAffixMobAndReward(t *testing.T) {
	a := proto.Affix{HP: 20, Attack: 10, Reward: 25}
	base := MonsterTpl{HP: 100, Atk: 50, DamageMin: 20, DamageMax: 40}
	worlds := []World{
		{tower: &towerRun{floor: 2, cfg: TowerConfig{HPStep: 50, AttackStep: 50}, affix: a}},
		{secret: &secretRun{tier: secretTier{HP: 50, Attack: 50}, affix: a}},
		{dungeon: &dungeonRun{size: 2, average: 1, cfg: DungeonConfig{HPMember: 50, AttackMember: 50}, affix: a}},
	}
	for i := range worlds {
		m := worlds[i].towerStats(base)
		if m.HP != 180 || m.Atk != 82 || m.DamageMin != 33 || m.DamageMax != 66 {
			t.Fatalf("mode %d: %+v", i, m)
		}
	}
	if (&World{}).towerStats(base).HP != base.HP {
		t.Fatal("open world modified")
	}
	if g, x := affixRewards(101, 200, a); g != 126 || x != 250 {
		t.Fatal(g, x)
	}
}
