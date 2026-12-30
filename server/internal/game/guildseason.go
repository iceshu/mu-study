package game

import (
	"fmt"
	"mirserver/internal/proto"
	"mirserver/internal/store"
	"time"
)

type GuildSeasonConfig struct{ Leader, Member []int }

func (c *GuildConfig) LoadSeason(path string) error {
	var s GuildSeasonConfig
	if err := readYAML(path, &s); err != nil {
		return err
	}
	if !validSpeedGold(s.Leader) || !validSpeedGold(s.Member) {
		return fmt.Errorf("guildseason.yaml: leader and member require three descending awards 1..1000000")
	}
	c.Season = &s
	return nil
}

func (b *guildBook) seasonBoard(g store.Guild, now time.Time) (*proto.GuildSeason, error) {
	c := b.cfg.Season
	s := &proto.GuildSeason{Month: ladderSeason(now), Leader: c.Leader, Member: c.Member, Top: []proto.GuildPlace{}, Me: proto.GuildPlace{GuildID: g.ID, Name: g.Name}}
	rows, err := b.db.GuildBoard(s.Month, g.ID)
	if err != nil {
		return nil, err
	}
	for _, p := range rows {
		if p.Rank <= 3 {
			s.Top = append(s.Top, p)
		}
		if p.GuildID == g.ID {
			s.Me = p
		}
	}
	return s, nil
}

func (r *Realm) settleGuildSeason(now time.Time) {
	b := r.guilds
	if b == nil || b.db == nil || b.cfg.Season == nil {
		return
	}
	c := b.cfg.Season
	sent, err := b.db.SettleGuildSeason(ladderSeason(now), func(month string, p proto.GuildPlace, id int64, leader bool) store.MailDraft {
		gold := c.Member[p.Rank-1]
		role := "成员"
		if leader {
			gold = c.Leader[p.Rank-1]
			role = "盟主"
		}
		return store.MailDraft{AccountID: id, Title: fmt.Sprintf("战盟赛季 · 第%d名", p.Rank), Body: fmt.Sprintf("%s 战盟「%s」累计贡献 %d，请查收%s奖励。", month, p.Name, p.Points, role), Attachments: []store.MailAttachment{{Gold: gold}}}
	})
	if err != nil {
		r.log.Error("guild season settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
