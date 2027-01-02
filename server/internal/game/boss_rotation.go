package game

import (
	"fmt"
	"time"

	"mirserver/internal/proto"
)

type bossDrop struct {
	Damage int `yaml:"damage"`
	Item   int `yaml:"item"`
}

type bossVariant struct {
	MonsterTpl int        `yaml:"monsterTpl"`
	Loot       []bossDrop `yaml:"loot"`
}

func (d *ContestConfig) validateRotation() error {
	seen := map[int]bool{}
	for _, v := range d.Rotation {
		if v.MonsterTpl <= 0 || seen[v.MonsterTpl] || len(v.Loot) == 0 || v.Loot[0].Damage != d.MinDamage {
			return fmt.Errorf("invalid contest variant %d", v.MonsterTpl)
		}
		seen[v.MonsterTpl] = true
		last := 0
		for _, tier := range v.Loot {
			if tier.Damage <= last || tier.Item <= 0 {
				return fmt.Errorf("invalid contest loot for %d", v.MonsterTpl)
			}
			last = tier.Damage
		}
	}
	return nil
}

// Use civil days, not uptime or the number of successful kills.
func (d *ContestConfig) variant(start int64) bossVariant {
	if len(d.Rotation) == 0 {
		return bossVariant{MonsterTpl: d.MonsterTpl}
	}
	t := time.UnixMilli(start).In(shanghai)
	days := time.Date(t.Year(), t.Month(), t.Day(), 0, 0, 0, 0, time.UTC).Unix() / 86400
	minute := time.Duration(t.Hour()*60+t.Minute()) * time.Minute
	index := int(days) * len(d.clock.periods)
	for _, p := range d.clock.periods {
		if p.start < minute {
			index++
		}
	}
	n := len(d.Rotation)
	return d.Rotation[(index%n+n)%n]
}

func (d *ContestConfig) slot(r *Realm, start int64) proto.BossSlot {
	v := d.variant(start)
	s := proto.BossSlot{StartMS: start, TplID: v.MonsterTpl, Name: r.content.Monsters[v.MonsterTpl].Name}
	if len(d.Rotation) == 0 {
		s.Name = d.Name
	}
	for _, t := range v.Loot {
		s.Loot = append(s.Loot, proto.BossDrop{Damage: t.Damage, Item: r.content.Items[t.Item].Name})
	}
	return s
}

func (v bossVariant) drop(damage int) int {
	for i := len(v.Loot) - 1; i >= 0; i-- {
		if damage >= v.Loot[i].Damage {
			return v.Loot[i].Item
		}
	}
	return 0
}
