package game

import (
	"fmt"
	"os"
	"time"
	"unicode/utf8"

	"mirserver/internal/proto"
)

func (c *Content) loadAffixes(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var list []proto.Affix
	if err := readYAML(path, &list); err != nil {
		return err
	}
	if len(list) < 2 {
		return fmt.Errorf("affix.yaml: need at least two weeks")
	}
	seen := map[string]bool{}
	for _, a := range list {
		if a.Name == "" || utf8.RuneCountInString(a.Name) > 4 || seen[a.Name] || min(a.HP, a.Attack) < 0 || max(a.HP, a.Attack) == 0 || a.Reward < 1 || max(a.HP, a.Attack, a.Reward) > 100 {
			return fmt.Errorf("affix.yaml: invalid or duplicate affix %+v", a)
		}
		seen[a.Name] = true
	}
	c.affixes = list
	return nil
}

// Snapshot on entry: Monday rollover cannot change a run between waves.
func (c *Content) weeklyAffix(now time.Time) proto.Affix {
	n := len(c.affixes)
	if n == 0 {
		return proto.Affix{}
	}
	epoch := time.Date(2026, 1, 5, 0, 0, 0, 0, shanghai)
	weeks := int(hallMonday(now).Sub(epoch) / (7 * 24 * time.Hour))
	return c.affixes[(weeks%n+n)%n]
}

func affixStats(m MonsterTpl, a proto.Affix) MonsterTpl {
	return (secretTier{HP: a.HP, Attack: a.Attack}).scale(m)
}

func affixRewards(gold, exp int, a proto.Affix) (int, int) {
	return gold * (100 + a.Reward) / 100, exp * (100 + a.Reward) / 100
}
