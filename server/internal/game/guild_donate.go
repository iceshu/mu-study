package game

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"slices"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func (c GuildConfig) validProgression() bool {
	return len(c.DonateOptions) > 0 && c.DonateDailyMax > 0 && c.DonateExpPerGold > 0 && slices.Min(c.DonateOptions) >= c.DonateExpPerGold && len(c.LevelExp) > 0 && slices.Min(c.LevelExp) > 0 && c.MemberCapPerLevel >= 0 && c.ExpBonusPctPerLevel >= 0
}

func guildLevel(exp int, cfg GuildConfig) (level, into, next int) {
	for i, cost := range cfg.LevelExp {
		if exp < cost {
			return i + 1, exp, cost
		}
		exp -= cost
	}
	return len(cfg.LevelExp) + 1, 0, 0
}
func memberCap(cfg GuildConfig, level int) int {
	return cfg.MaxMembers + (level-1)*cfg.MemberCapPerLevel
}
func expBonusPct(cfg GuildConfig, level int) int { return level * cfg.ExpBonusPctPerLevel }

func (b *guildBook) bonusPct(account int64) int {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.bonus[account].current(time.Now()).exp
}

func (w *World) onGuildDonate(sess *net.Session, f proto.Frame) {
	var req proto.GuildDonateReq
	if json.Unmarshal(f.Payload, &req) != nil {
		_ = sess.Send(proto.CmdS2CGuildResult, f.Seq, proto.GuildResult{Msg: msgBadPayload})
		return
	}
	seq := f.Seq
	w.post(func(w *World) {
		result := w.guildDonate(w.playerOf(sess), req.Gold)
		_ = sess.Send(proto.CmdS2CGuildResult, seq, result)
	})
}

func (w *World) guildDonate(e *Entity, gold int) proto.GuildResult {
	if e == nil {
		return proto.GuildResult{Msg: msgNotInGame}
	}
	if w.realm.guildStore() == nil {
		return proto.GuildResult{Msg: msgGuildNoStore}
	}
	b := w.realm.guilds
	cfg := b.cfg
	ctx := context.Background()
	m, err := b.db.GetMember(ctx, e.AccountID)
	if errors.Is(err, store.ErrGuildMemberNotFound) {
		return proto.GuildResult{Msg: msgNotInGuild}
	}
	if err != nil {
		return proto.GuildResult{Msg: msgGuildNoStore}
	}
	if gold <= 0 || cfg.DonateExpPerGold <= 0 || !slices.Contains(cfg.DonateOptions, gold) {
		return proto.GuildResult{Msg: "bad donate tier"}
	}
	if e.Gold < gold {
		return proto.GuildResult{Msg: msgNotEnoughGold}
	}
	gain := gold / cfg.DonateExpPerGold
	e.Gold -= gold
	w.savePlayer(e)
	total, _, _, err := b.db.Donate(ctx, e.AccountID, m.GuildID, dailyDate(time.Now()), cfg.DonateDailyMax, gain)
	if err != nil {
		e.Gold += gold
		w.savePlayer(e)
		if errors.Is(err, store.ErrGuildDonateLimit) {
			return proto.GuildResult{Msg: store.ErrGuildDonateLimit.Error()}
		}
		return proto.GuildResult{Msg: msgGuildNoStore}
	}
	e.ach.Contribution += gain
	e.dirty = true
	b.pushGuild(m.GuildID)
	w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
	old, _, _ := guildLevel(total-gain, cfg)
	level, _, _ := guildLevel(total, cfg)
	if level > old {
		b.broadcastChat(m.GuildID, proto.ChatMsg{FromName: "系统", Channel: "guild", Text: fmt.Sprintf("战盟升至 Lv.%d！", level)}, nil)
	}
	return proto.GuildResult{OK: true, Msg: "donated", Gold: e.Gold}
}
