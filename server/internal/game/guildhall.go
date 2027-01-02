package game

import (
	"context"
	"encoding/json"
	"errors"
	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func (w *World) onGuildHall(sess *net.Session, f proto.Frame) {
	var q proto.GuildHallReq
	if json.Unmarshal(f.Payload, &q) != nil || q.GuildID <= 0 {
		_ = sess.Send(proto.CmdS2CGuildHall, f.Seq, proto.GuildHallResult{Msg: msgBadPayload})
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(sess)
		if e == nil {
			_ = sess.Send(proto.CmdS2CGuildHall, f.Seq, proto.GuildHallResult{Msg: msgNotInGame})
			return
		}
		ctx := context.Background()
		err := error(nil)
		if q.Action != "info" && q.Action != "quests" {
			err = w.realm.guilds.db.GuildHallAction(ctx, q.GuildID, e.AccountID, q.Action, q.ID)
		}
		h, qs, readErr := w.realm.guilds.db.GuildHall(ctx, q.GuildID)
		if err == nil {
			err = readErr
		}
		res := proto.GuildHallResult{OK: err == nil, Hall: h, Quests: qs}
		if err != nil {
			res.Msg = err.Error()
			if errors.Is(err, store.ErrGuildHallDenied) {
				res.Msg = "仅盟主可升级大厅"
			}
			if errors.Is(err, store.ErrGuildQuestState) {
				res.Msg = "任务状态已更新，请刷新"
			}
		}
		_ = sess.Send(proto.CmdS2CGuildHall, f.Seq, res)
		if err == nil {
			w.realm.guilds.pushGuild(q.GuildID)
		}
	})
}
