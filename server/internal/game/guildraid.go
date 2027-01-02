package game

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

const pactRaidPct = 10

type RaidConfig struct {
	shop                        *proto.GuildSupply
	Auction                     *GuildAuctionConfig `yaml:"-"`
	Boss                        string
	HP, Daily, Base, Cap, Funds int
	Scale                       []int
	Tiers                       []proto.RaidTier
}

func (c *GuildConfig) LoadRaid(path string, items map[int]ItemTpl) error {
	var r RaidConfig
	if err := readYAML(path, &r); err != nil {
		return err
	}
	if r.Boss == "" || r.HP < 3 || r.Daily < 1 || r.Base < 1 || r.Cap < r.Base || r.Funds < 1 || len(r.Scale) != 3 || len(r.Tiers) != 3 {
		return errors.New("invalid guild raid rules")
	}
	last := 0
	for i, t := range r.Tiers {
		if t.Damage <= last || t.Damage > r.HP || items[t.Tpl].Name == "" || r.Scale[i] < 1 || r.Scale[i] > 100 {
			return fmt.Errorf("invalid guild raid tier or phase %d", i+1)
		}
		last = t.Damage
		r.Tiers[i].Name = items[t.Tpl].Name
	}
	r.shop = c.Shop
	c.Raid = &r
	return nil
}

func (r *RaidConfig) snapshot(p *store.RaidProgress, now time.Time) *proto.GuildRaid {
	week := hallMonday(now).Format(time.DateOnly)
	if p.Week != week {
		*p = store.RaidProgress{Week: week, Members: map[int64]int{}, Paid: map[int64]int{}}
	}
	damage := min(r.HP, p.Damage)
	if p.Defeated { // A config change must not reopen a paid boss.
		damage = r.HP
	}
	phase := min(2, 3*damage/r.HP)
	return &proto.GuildRaid{
		Day: dailyDate(now), Boss: r.Boss, HP: r.HP, Damage: damage,
		Phase: phase + 1, Scale: r.Scale[phase], Daily: r.Daily, Funds: r.Funds, Tiers: r.Tiers,
	}
}

// ChangeSupply commits progress, daily attempts, funds and any mail together.
func (r *RaidConfig) strike(e *Entity, req proto.GuildRaidReq, now time.Time, dealt *int) store.SupplyChange {
	return func(_, _ int, _ bool, s *store.GuildSupply, q *store.GuildQuota) (*store.MailDraft, error) {
		p := &s.Raid
		view := r.snapshot(p, now)
		switch {
		case req.Day != view.Day || req.Hit != q.RaidHits+1:
			return nil, supplyDenied("远征进度已更新，请刷新")
		case q.RaidHits >= r.Daily:
			return nil, supplyDenied("今日出征次数已用完")
		case view.Damage >= r.HP:
			return nil, supplyDenied("本周首领已讨伐")
		}
		power := min(r.Cap, r.Base+e.Level+max(e.Atk, e.Matk))
		boost := 0
		if s.Allied {
			boost = pactRaidPct
		}
		if r.shop != nil {
			for _, k := range r.shop.Skills {
				if s.Active[k.ID] {
					boost += k.Raid
				}
			}
		}
		*dealt = min(r.HP-p.Damage, max(1, power*view.Scale*(100+boost)/10000))
		q.RaidHits++
		p.Damage += *dealt
		id := e.AccountID
		p.Members[id] += *dealt
		if p.Damage == r.HP {
			p.Defeated = true
			s.RaidFunds += r.Funds
			if a := r.Auction; a != nil {
				lot := a.RaidLot
				lot.Deadline = now.Unix() + a.Seconds
				s.NewLot = &lot
			}
		}
		var loot []store.MailAttachment
		for i, t := range r.Tiers {
			if p.Members[id] >= t.Damage && p.Paid[id] <= i {
				loot = append(loot, store.MailAttachment{TplID: t.Tpl, Count: 1})
				p.Paid[id] = i + 1
			}
		}
		if len(loot) == 0 {
			return nil, nil
		}
		return &store.MailDraft{Sender: "战盟", Title: "战盟远征", Body: fmt.Sprintf("%s · 本周贡献 %d", r.Boss, p.Members[id]), Attachments: loot}, nil
	}
}

func (w *World) guildRaid(e *Entity, req proto.GuildRaidReq) proto.GuildResult {
	if e == nil || e.Dead {
		return proto.GuildResult{Msg: "当前无法出征"}
	}
	if w.realm.guildStore() == nil || w.realm.guilds.cfg.Raid == nil {
		return proto.GuildResult{Msg: msgGuildNoStore}
	}
	b := w.realm.guilds
	now := time.Now()
	var damage int
	mid, err := b.db.ChangeSupply(context.Background(), req.GuildID, e.AccountID, dailyDate(now), b.cfg.Raid.strike(e, req, now, &damage))
	if err != nil {
		var denied supplyDenied
		if errors.As(err, &denied) {
			return proto.GuildResult{Msg: denied.Error()}
		}
		if errors.Is(err, store.ErrGuildMemberNotFound) {
			return proto.GuildResult{Msg: msgNotInGuild}
		}
		return proto.GuildResult{Msg: msgGuildNoStore}
	}
	b.pushGuild(req.GuildID)
	msg := fmt.Sprintf("远征造成 %d 伤害", damage)
	if mid != 0 {
		msg += " · 奖励已寄出"
		w.send(e, proto.CmdS2CMailNotify, 0, proto.MailNotify{ID: mid, Title: "战盟远征", Msg: msg})
	}
	return proto.GuildResult{OK: true, Msg: msg}
}

func (w *World) onGuildRaid(sess *net.Session, f proto.Frame) {
	var req proto.GuildRaidReq
	if json.Unmarshal(f.Payload, &req) != nil || req.GuildID <= 0 || req.Hit < 1 || req.Day == "" {
		_ = sess.Send(proto.CmdS2CGuildResult, f.Seq, proto.GuildResult{Msg: msgBadPayload})
		return
	}
	w.post(func(w *World) { _ = sess.Send(proto.CmdS2CGuildResult, f.Seq, w.guildRaid(w.playerOf(sess), req)) })
}
