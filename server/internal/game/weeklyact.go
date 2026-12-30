package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type weeklyActConfig struct{ Milestones []struct{ Points, Gold int } }

func (c *Content) loadWeeklyAct(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg weeklyActConfig
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if len(cfg.Milestones) != len(store.WeeklyActProgress{}.Claimed) {
		return fmt.Errorf("weeklyact.yaml: expected three milestones")
	}
	maxPoints, prev := 0, 0
	for _, t := range c.Daily.Tasks {
		maxPoints += 7 * t.Points
	}
	for _, m := range cfg.Milestones {
		if m.Points <= prev || m.Points > maxPoints || m.Gold < 1 || m.Gold > 1000000 {
			return fmt.Errorf("weeklyact.yaml: invalid milestone %+v", m)
		}
		prev = m.Points
	}
	c.WeeklyAct = cfg
	return nil
}

func (w *World) fillWeeklyAct(e *Entity, now time.Time, s *proto.DailyState) {
	tiers := w.content.WeeklyAct.Milestones
	if len(tiers) == 0 {
		return
	}
	week := dailyDate(hallMonday(now))
	p := &e.ach.WeeklyAct
	if p.Week != week {
		*p = store.WeeklyActProgress{Week: week}
	}
	a := &proto.WeeklyActState{Week: week, Points: p.Points}
	for i, m := range tiers {
		a.Milestones = append(a.Milestones, proto.WeeklyActTier{Points: m.Points, Gold: m.Gold, Claimed: p.Claimed[i]})
		if !p.Claimed[i] && p.Points >= m.Points {
			s.Claimable = true
		}
	}
	s.WeeklyAct = a
}

func (w *World) claimWeeklyAct(e *Entity, req proto.DailyClaim, now time.Time) proto.DailyResult {
	next := *e
	s := w.dailyState(&next, now)
	if s.Date != req.Date || s.WeeklyAct == nil {
		return proto.DailyResult{Msg: "宴席已刷新或未开放"}
	}
	for i, m := range s.WeeklyAct.Milestones {
		if m.Points != req.ID || m.Claimed || s.WeeklyAct.Points < m.Points {
			continue
		}
		db, ok := w.players.(*store.SQLiteStore)
		if !ok || e.AccountID <= 0 {
			return proto.DailyResult{Msg: "邮件服务不可用"}
		}
		next.ach.WeeklyAct.Claimed[i] = true
		mail, err := db.SaveWeeklyAct(w.snapshotPlayer(&next), store.MailDraft{AccountID: e.AccountID, Title: fmt.Sprintf("周常宴席 · %d 活跃", m.Points), Body: s.WeeklyAct.Week + " 起的本周宴席奖励，请查收。", Attachments: []store.MailAttachment{{Gold: m.Gold}}})
		if err != nil {
			return proto.DailyResult{Msg: "保存失败，请重试"}
		}
		*e = next
		w.send(e, proto.CmdS2CMailNotify, 0, proto.MailNotify{ID: mail.ID, Title: mail.Title, Msg: "新邮件：" + mail.Title})
		return proto.DailyResult{OK: true, Msg: "宴席奖励已寄往邮箱"}
	}
	return proto.DailyResult{Msg: "未达成或已领取"}
}
