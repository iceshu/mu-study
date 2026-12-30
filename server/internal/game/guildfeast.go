package game

import (
	"context"
	"encoding/json"
	"errors"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type FeastConfig struct {
	Exp  int
	Gold int
}

func (c *GuildConfig) LoadFeast(path string) error {
	var f FeastConfig
	if err := readYAML(path, &f); err != nil {
		return err
	}
	if f.Exp < 1 || f.Exp > 100 || f.Gold < 1 || f.Gold > 1000000 {
		return errors.New("invalid guild feast exp or gold")
	}
	c.Feast = &f
	return nil
}

func (f FeastConfig) change(req proto.GuildFeastReq) store.SupplyChange {
	return func(_, _ int, leader bool, s *store.GuildSupply, q *store.GuildQuota) (*store.MailDraft, error) {
		switch req.Action {
		case "open":
			if !leader {
				return nil, supplyDenied("仅盟主可开宴")
			}
			if s.FeastDay == req.Day {
				return nil, supplyDenied("今日已开宴")
			}
			s.FeastDay = req.Day
			return nil, nil
		case "join":
			if s.FeastDay != req.Day {
				return nil, supplyDenied("今日尚未开宴")
			}
			if q.FeastGuild != 0 {
				return nil, supplyDenied("今日已赴宴")
			}
			q.FeastGuild = req.GuildID
			return &store.MailDraft{Sender: "战盟", Title: "战盟宴会", Body: "赴宴礼金，请查收。", Attachments: []store.MailAttachment{{Gold: f.Gold}}}, nil
		default:
			return nil, supplyDenied(msgBadPayload)
		}
	}
}

func (w *World) guildFeast(e *Entity, req proto.GuildFeastReq) proto.GuildResult {
	if e == nil || e.Dead {
		return proto.GuildResult{Msg: "当前无法赴宴"}
	}
	if w.realm.guildStore() == nil || w.realm.guilds.cfg.Feast == nil {
		return proto.GuildResult{Msg: msgGuildNoStore}
	}
	b := w.realm.guilds
	day := dailyDate(time.Now())
	if req.Day != day {
		return proto.GuildResult{Msg: "宴会日期已更新，请刷新"}
	}
	mid, err := b.db.ChangeSupply(context.Background(), req.GuildID, e.AccountID, day, b.cfg.Feast.change(req))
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
	msg := "已开宴，请盟友入席"
	if mid != 0 {
		msg = "经验加成已生效，礼金已寄出"
		w.send(e, proto.CmdS2CMailNotify, 0, proto.MailNotify{ID: mid, Title: "战盟宴会", Msg: msg})
	}
	return proto.GuildResult{OK: true, Msg: msg}
}

func (w *World) onGuildFeast(sess *net.Session, f proto.Frame) {
	var req proto.GuildFeastReq
	if json.Unmarshal(f.Payload, &req) != nil || req.GuildID <= 0 {
		_ = sess.Send(proto.CmdS2CGuildResult, f.Seq, proto.GuildResult{Msg: msgBadPayload})
		return
	}
	w.post(func(w *World) { _ = sess.Send(proto.CmdS2CGuildResult, f.Seq, w.guildFeast(w.playerOf(sess), req)) })
}
