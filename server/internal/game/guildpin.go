package game

import (
	"context"
	"encoding/json"
	"errors"
	"strings"
	"time"
	"unicode"
	"unicode/utf8"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type PinConfig struct{ Limit, Hours int }

func (c *GuildConfig) LoadPin(path string) error {
	var p PinConfig
	if err := readYAML(path, &p); err != nil {
		return err
	}
	if p.Limit < 1 || p.Limit > 256 || p.Hours < 1 || p.Hours > 720 {
		return errors.New("invalid guild pin rules")
	}
	c.Pin = &p
	return nil
}

func (b *guildBook) changePin(actor int64, req proto.GuildPinReq, now time.Time) proto.GuildResult {
	if b == nil || b.db == nil || b.cfg.Pin == nil {
		return proto.GuildResult{Msg: msgGuildNoStore}
	}
	ctx := context.Background()
	var err error
	switch req.Action {
	case "publish":
		text := strings.TrimSpace(req.Text)
		if text == "" || utf8.RuneCountInString(text) > b.cfg.Pin.Limit || strings.IndexFunc(text, unicode.IsControl) >= 0 {
			return proto.GuildResult{Msg: "请检查公告长度和内容"}
		}
		err = b.db.PublishPin(ctx, req.GuildID, actor, text, now.Unix()+int64(b.cfg.Pin.Hours)*3600)
	case "read":
		err = b.db.ReadPin(ctx, req.GuildID, actor, req.ID, now.Unix())
	case "promote", "demote":
		err = b.db.SetOfficer(ctx, req.GuildID, actor, req.Target, req.Action == "promote")
	default:
		return proto.GuildResult{Msg: msgBadPayload}
	}
	if errors.Is(err, store.ErrPinDenied) {
		return proto.GuildResult{Msg: "权限不足或公告已失效，请刷新"}
	}
	if err != nil {
		return proto.GuildResult{Msg: msgGuildNoStore}
	}
	b.pushGuild(req.GuildID)
	return proto.GuildResult{OK: true, Msg: msgOK}
}

func (w *World) onGuildPin(sess *net.Session, f proto.Frame) {
	var req proto.GuildPinReq
	if json.Unmarshal(f.Payload, &req) != nil || req.GuildID <= 0 {
		_ = sess.Send(proto.CmdS2CGuildResult, f.Seq, proto.GuildResult{Msg: msgBadPayload})
		return
	}
	w.post(func(w *World) {
		res := proto.GuildResult{Msg: msgNotInGame}
		if e := w.playerOf(sess); e != nil && w.realm != nil {
			res = w.realm.guilds.changePin(e.AccountID, req, time.Now())
		}
		_ = sess.Send(proto.CmdS2CGuildResult, f.Seq, res)
	})
}
