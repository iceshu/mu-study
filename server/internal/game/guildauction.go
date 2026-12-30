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

type GuildAuctionConfig struct {
	store.RaidLot `yaml:",inline"`
	Seconds       int64
}

func (r *RaidConfig) LoadAuction(path string, items map[int]ItemTpl) error {
	var c GuildAuctionConfig
	if err := readYAML(path, &c); err != nil {
		return err
	}
	item := items[c.Tpl]
	if item.Name == "" || c.Count < 1 || c.Count > item.Stack || c.Start < 1 || c.Step < 1 || c.Seconds < 60 || c.Seconds > 604800 {
		return errors.New("invalid guild auction rules")
	}
	c.Name = item.Name
	r.Auction = &c
	return nil
}

func (w *World) onGuildBid(sess *net.Session, f proto.Frame) {
	var req proto.GuildBid
	if json.Unmarshal(f.Payload, &req) != nil || req.GuildID <= 0 || req.Lot <= 0 || req.Price <= 0 {
		_ = sess.Send(proto.CmdS2CGuildResult, f.Seq, proto.GuildResult{Msg: msgBadPayload})
		return
	}
	w.post(func(w *World) {
		res := proto.GuildResult{Msg: msgGuildNoStore}
		if e, db := w.playerOf(sess), w.realm.guildStore(); e != nil && db != nil {
			err := db.BidGuildLot(context.Background(), e.AccountID, req)
			switch err {
			case nil:
				res = proto.GuildResult{OK: true, Msg: "出价成功 · 暂时领先"}
				w.realm.guilds.pushGuild(req.GuildID)
			case store.ErrGuildMemberNotFound:
				res.Msg = msgNotInGuild
			case store.ErrGuildBid, store.ErrGuildBalance:
				res.Msg = err.Error()
			default:
				w.log.Error("guild bid", "err", err)
			}
		}
		_ = sess.Send(proto.CmdS2CGuildResult, f.Seq, res)
	})
}

func (r *Realm) tickGuildLots(now time.Time) {
	if r.guildStore() == nil || r.guilds.cfg.Raid == nil || r.guilds.cfg.Raid.Auction == nil || now.Before(r.nextLotScan) {
		return
	}
	r.nextLotScan = now.Add(2 * time.Second)
	for i := 0; i < 10; i++ {
		gid, m, err := r.guilds.db.SettleGuildLot(context.Background(), now.Unix())
		if err != nil {
			r.log.Error("guild settlement", "err", err)
			return
		}
		if gid == 0 {
			return
		}
		if m.ID != 0 {
			r.notifyMails([]store.Mail{m})
		}
		r.guilds.pushGuild(gid)
	}
}
