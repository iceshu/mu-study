package game

import (
	"fmt"
	"os"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type monthSigninConfig struct{ Milestones []struct{ Days, Gold int } }

func (c *Content) loadMonthSignin(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg monthSigninConfig
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if len(c.Daily.Signin) != 7 || len(cfg.Milestones) != len(store.MonthSigninProgress{}.Claimed) {
		return fmt.Errorf("monthsignin.yaml: requires daily signin and four milestones")
	}
	for i, m := range cfg.Milestones {
		if m.Days != (i+1)*7 || m.Gold < 1 || m.Gold > 1000000 {
			return fmt.Errorf("monthsignin.yaml: invalid milestone %+v", m)
		}
	}
	c.MonthSignin = cfg
	return nil
}

func (w *World) fillMonthSignin(e *Entity, s *proto.DailyState) {
	tiers := w.content.MonthSignin.Milestones
	if len(tiers) == 0 {
		return
	}
	month := s.Date[:7] // dailyDate uses Shanghai YYYY-MM-DD
	p := &e.ach.MonthSignin
	if p.Month != month {
		*p = store.MonthSigninProgress{Month: month}
	}
	state := &proto.MonthSigninState{Month: month, Days: p.Days}
	for i, m := range tiers {
		state.Milestones = append(state.Milestones, proto.MonthSigninTier{Days: m.Days, Gold: m.Gold, Claimed: p.Claimed[i]})
		if p.Days >= m.Days && !p.Claimed[i] {
			s.Claimable = true
		}
	}
	s.MonthSignin = state
}
