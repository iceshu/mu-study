package game

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"slices"
	"strings"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type guildBonus struct {
	held                       [5]bool
	feastExp                   int
	feastDay                   string
	exp, gold, mapExp, mapGold int
	until                      time.Time
}

// Expire daily and weekly buffs even when nobody has refreshed the guild panel.
func (v guildBonus) current(now time.Time) guildBonus {
	if v.feastExp > 0 && dailyDate(now) == v.feastDay {
		v.exp += v.feastExp
	}
	if now.Before(v.until) {
		v.exp += v.mapExp
		v.gold += v.mapGold
	}
	return v
}

func (b *guildBook) goldPct(id int64) int {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.bonus[id].current(time.Now()).gold
}

func (c *GuildConfig) LoadShop(path string, items map[int]ItemTpl) error {
	var shop proto.GuildSupply
	if err := readYAML(path, &shop); err != nil {
		return err
	}
	if len(shop.Offers) == 0 || len(shop.Skills) == 0 {
		return errors.New("empty guild shop")
	}
	seen := map[int]bool{}
	for i, o := range shop.Offers {
		if o.Earned < 0 || seen[o.Tpl] || items[o.Tpl].Name == "" || o.Cost < 1 || o.Level < 1 || o.Level > len(c.LevelExp)+1 || o.Daily < 1 {
			return fmt.Errorf("invalid guild offer %+v", o)
		}
		seen[o.Tpl] = true
		shop.Offers[i].Name = items[o.Tpl].Name
	}
	seen = map[int]bool{0: true}
	for _, s := range shop.Skills {
		if s.ID <= 0 || seen[s.ID] || !seen[s.Parent] || !seen[s.Also] || (s.Also != 0 && (s.Parent == 0 || s.Parent == s.Also)) || s.Name == "" || s.Cost < 1 || s.Level < 1 || s.Level > len(c.LevelExp)+1 || s.Exp < 0 || s.Gold < 0 || s.Raid < 0 || s.Raid > 100 || s.Exp+s.Gold+s.Raid == 0 {
			return fmt.Errorf("invalid guild skill %+v", s)
		}
		seen[s.ID] = true
	}
	c.Shop = &shop
	return nil
}

func (c GuildConfig) supplySnapshot(exp int, s store.GuildSupply, b *guildBonus) *proto.GuildSupply {
	out := &proto.GuildSupply{Funds: exp + s.RaidFunds - s.Used, Offers: slices.Clone(c.Shop.Offers), Skills: slices.Clone(c.Shop.Skills)}
	for i, o := range out.Offers {
		out.Offers[i].Stock = s.Stock[o.Tpl]
	}
	for i, k := range out.Skills {
		if s.Active[k.ID] {
			out.Skills[i].Active = true
			b.exp += k.Exp
			b.gold += k.Gold
		}
	}
	return out
}

type supplyDenied string

func (e supplyDenied) Error() string { return string(e) }

func (c GuildConfig) changeSupply(req proto.GuildShopReq) store.SupplyChange {
	return func(exp, points int, leader bool, s *store.GuildSupply, q *store.GuildQuota) (*store.MailDraft, error) {
		level, _, _ := guildLevel(exp, c)
		if req.Action == "learn" {
			if !leader {
				return nil, supplyDenied("仅盟主可激活")
			}
			for _, k := range c.Shop.Skills {
				if k.ID != req.ID {
					continue
				}
				switch {
				case s.Active[k.ID]:
					return nil, supplyDenied("技能已激活")
				case level < k.Level:
					return nil, supplyDenied("战盟等级不足")
				case k.Parent != 0 && !s.Active[k.Parent] || k.Also != 0 && !s.Active[k.Also]:
					return nil, supplyDenied("请先激活前置技能")
				case exp+s.RaidFunds-s.Used < k.Cost:
					return nil, supplyDenied("可用盟经验不足")
				}
				s.Used += k.Cost
				s.Active[k.ID] = true
				return nil, nil
			}
			return nil, supplyDenied(msgBadPayload)
		}
		for _, o := range c.Shop.Offers {
			if o.Tpl != req.ID {
				continue
			}
			if level < o.Level {
				return nil, supplyDenied("战盟等级不足")
			}
			if points < o.Earned {
				return nil, supplyDenied(fmt.Sprintf("本盟累计贡献需达到 %d", o.Earned))
			}
			switch req.Action {
			case "take":
				if q.Taken[o.Tpl] >= o.Daily {
					return nil, supplyDenied("今日领取已达上限")
				}
				if s.Stock[o.Tpl] < 1 {
					return nil, supplyDenied("库存不足")
				}
				s.Stock[o.Tpl]--
				q.Taken[o.Tpl]++
			case "stock", "buy":
				if q.Bought[o.Tpl] >= o.Daily {
					return nil, supplyDenied("今日兑换已达上限")
				}
				if points-q.Spent < o.Cost {
					return nil, supplyDenied("贡献不足")
				}
				q.Spent += o.Cost
				q.Bought[o.Tpl]++
				if req.Action == "stock" {
					s.Stock[o.Tpl]++
					return nil, nil
				}
			default:
				return nil, supplyDenied(msgBadPayload)
			}
			return &store.MailDraft{Sender: "战盟", Title: "战盟物资", Body: o.Name, Attachments: []store.MailAttachment{{TplID: o.Tpl, Count: 1}}}, nil
		}
		return nil, supplyDenied(msgBadPayload)
	}
}

func (w *World) guildShop(e *Entity, req proto.GuildShopReq) proto.GuildResult {
	if e == nil {
		return proto.GuildResult{Msg: msgNotInGame}
	}
	if w.realm.guildStore() == nil || w.realm.guilds.cfg.Shop == nil {
		return proto.GuildResult{Msg: msgGuildNoStore}
	}
	b := w.realm.guilds
	if strings.HasPrefix(req.Action, "pact_") {
		ids, err := b.db.ChangePact(context.Background(), req.GuildID, e.AccountID, int64(req.ID), req.Action)
		if err != nil {
			return proto.GuildResult{Msg: "仅盟主可操作，请刷新联盟状态"}
		}
		for _, gid := range ids {
			b.pushGuild(gid)
		}
		return proto.GuildResult{OK: true, Msg: "联盟关系已更新"}
	}
	mid, err := b.db.ChangeSupply(context.Background(), req.GuildID, e.AccountID, dailyDate(time.Now()), b.cfg.changeSupply(req))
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
	msg := "战盟技能已激活"
	if mid != 0 {
		msg = "物资已发至邮箱"
		w.send(e, proto.CmdS2CMailNotify, 0, proto.MailNotify{ID: mid, Title: "战盟物资", Msg: msg})
	} else if req.Action == "stock" {
		msg = "已存入战盟仓库"
	}
	return proto.GuildResult{OK: true, Msg: msg}
}

func (w *World) onGuildShop(sess *net.Session, f proto.Frame) {
	var req proto.GuildShopReq
	if json.Unmarshal(f.Payload, &req) != nil || req.ID <= 0 || req.GuildID <= 0 {
		_ = sess.Send(proto.CmdS2CGuildResult, f.Seq, proto.GuildResult{Msg: msgBadPayload})
		return
	}
	w.post(func(w *World) { _ = sess.Send(proto.CmdS2CGuildResult, f.Seq, w.guildShop(w.playerOf(sess), req)) })
}
