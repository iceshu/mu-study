package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/proto"
)

type ComboRules struct {
	WindowMS int `yaml:"window_ms"`
	Tiers    []struct{ Hits, Bonus int }
}

func (c *Content) loadCombo(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var rules ComboRules
	if err := readYAML(path, &rules); err != nil {
		return err
	}
	if rules.WindowMS < 500 || rules.WindowMS > 30000 || len(rules.Tiers) == 0 {
		return fmt.Errorf("%s: invalid combo window or empty tiers", path)
	}
	hits, bonus := 1, 0
	for _, tier := range rules.Tiers {
		if tier.Hits <= hits || tier.Bonus <= bonus || tier.Bonus > 100 {
			return fmt.Errorf("%s: invalid combo tier %+v", path, tier)
		}
		hits, bonus = tier.Hits, tier.Bonus
	}
	c.Combo = rules
	return nil
}

type comboChain struct {
	skill, link int
	last        time.Time
	hits        int
}

// All targets of a single splash/cleave share the cast timestamp. Award one
// step and apply the same tier to each target, independent of iteration order.
func (r ComboRules) hit(e *Entity, now time.Time) *proto.Combo {
	return r.skillHit(e, now, 0)
}

func (r ComboRules) skillHit(e *Entity, now time.Time, id int) *proto.Combo {
	if r.WindowMS == 0 || e == nil || e.Kind != "player" || e.Dead {
		return nil
	}
	chain := &e.combo
	gap := now.Sub(chain.last)
	if gap < 0 || gap > time.Duration(r.WindowMS)*time.Millisecond {
		chain.hits = 0
	}
	if chain.hits == 0 || gap != 0 {
		chain.link = 0
		if chain.hits > 0 && chain.skill > 1 && id > 1 && chain.skill != id {
			chain.link = 10
		}
		chain.skill = id
		chain.hits++
		chain.last = now
	}
	if chain.hits > e.comboBest {
		e.comboBest = chain.hits
		e.dirty = true
	}
	state := &proto.Combo{Hits: chain.hits, Best: e.comboBest, WindowMS: r.WindowMS}
	for _, tier := range r.Tiers {
		if state.Hits < tier.Hits {
			state.NextHits, state.NextBonus = tier.Hits, tier.Bonus
			break
		}
		state.Bonus = tier.Bonus
	}
	state.LinkBonus = chain.link
	state.Bonus += chain.link
	return state
}
