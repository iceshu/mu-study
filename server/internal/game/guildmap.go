package game

import (
	"context"
	"encoding/json"
	"errors"
	"slices"
	"strings"
	"time"
	"unicode/utf8"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type GuildMapConfig struct {
	Daily int
	Nodes []proto.GuildMapNode
}

func (c *GuildConfig) LoadMap(path string) error {
	var m GuildMapConfig
	if err := readYAML(path, &m); err != nil {
		return err
	}
	if m.Daily < 1 || m.Daily > 5 || len(m.Nodes) != 5 {
		return errors.New("invalid guild map size or daily limit")
	}
	for _, n := range m.Nodes {
		if strings.TrimSpace(n.Name) == "" || utf8.RuneCountInString(n.Name) > 4 || n.Exp < 0 || n.Exp > 10 || n.Gold < 0 || n.Gold > 10 || n.Exp+n.Gold == 0 {
			return errors.New("invalid guild map node")
		}
	}
	c.Map = &m
	return nil
}

// The two passes can be taken in either order; the fortress needs both.
func (c *GuildMapConfig) snapshot(s *store.GuildSupply, now time.Time) *proto.GuildMap {
	week := hallMonday(now).Format(time.DateOnly)
	if s.MapWeek != week {
		s.MapWeek = week
		s.Captured = [5]bool{}
	}
	held := s.Captured
	unlocked := [5]bool{true, held[0], held[0], held[1] && held[2], held[3]}
	view := &proto.GuildMap{Day: dailyDate(now), Week: week, Daily: c.Daily, Nodes: slices.Clone(c.Nodes)}
	for i, n := range view.Nodes {
		view.Nodes[i].Taken = held[i]
		view.Nodes[i].Open = unlocked[i] && !held[i]
		if held[i] {
			view.Exp += n.Exp
			view.Gold += n.Gold
		}
	}
	return view
}

func (c *GuildMapConfig) capture(req proto.GuildCapture, now time.Time) store.SupplyChange {
	return func(_, _ int, _ bool, s *store.GuildSupply, q *store.GuildQuota) (*store.MailDraft, error) {
		v := c.snapshot(s, now)
		switch {
		case req.Day != v.Day || req.Attempt != q.Captures+1:
			return nil, supplyDenied("远征日期或次数已更新，请刷新")
		case q.Captures >= c.Daily:
			return nil, supplyDenied("今日占领次数已用完")
		case req.Node < 1 || req.Node > len(v.Nodes) || !v.Nodes[req.Node-1].Open:
			return nil, supplyDenied("据点已占领或尚未开放")
		}
		s.Captured[req.Node-1] = true
		q.Captures++
		return nil, nil
	}
}

func (w *World) guildCapture(e *Entity, req proto.GuildCapture) proto.GuildResult {
	if e == nil || e.Dead {
		return proto.GuildResult{Msg: "当前无法占领"}
	}
	if w.realm.guildStore() == nil || w.realm.guilds.cfg.Map == nil {
		return proto.GuildResult{Msg: msgGuildNoStore}
	}
	b := w.realm.guilds
	now := time.Now()
	_, err := b.db.ChangeSupply(context.Background(), req.GuildID, e.AccountID, dailyDate(now), b.cfg.Map.capture(req, now))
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
	return proto.GuildResult{OK: true, Msg: "占领成功 · 全盟加成已生效"}
}

func (w *World) onGuildCapture(sess *net.Session, f proto.Frame) {
	var req proto.GuildCapture
	if json.Unmarshal(f.Payload, &req) != nil || req.GuildID <= 0 {
		_ = sess.Send(proto.CmdS2CGuildResult, f.Seq, proto.GuildResult{Msg: msgBadPayload})
		return
	}
	w.post(func(w *World) { _ = sess.Send(proto.CmdS2CGuildResult, f.Seq, w.guildCapture(w.playerOf(sess), req)) })
}
