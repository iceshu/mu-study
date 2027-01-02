package game

import (
	"strconv"
	"time"
)

// A string preserves nanoseconds through JSON/Godot. A stale UI cannot accept a new offer.
func summonToken(i partyInvite) string { return strconv.FormatInt(i.at.UnixNano(), 10) }

// Caller holds the presence lock. Only the recipient's world may move them.
func (b *friendBook) friendSummon(w *World, e *Entity, action, name, token string, now time.Time) (*World, int, int, string) {
	fail := func(msg string) (*World, int, int, string) { return nil, 0, 0, msg }
	id := e.AccountID
	u := b.users[id]
	if u == nil || u.session == nil || u.session != e.sess {
		return fail("请重新登录")
	}
	u.observe(e)
	for k, p := range u.pairs {
		v := b.users[k]
		if k == id || p.Sender != mutual || p.Blocks != 0 || v == nil || v.name != name || v.session == nil {
			continue
		}
		if action == "summon" {
			if now.Before(u.nextSummon) {
				return fail("召唤冷却中 · 每分钟一次")
			}
			if v.summon.from != 0 && now.Sub(v.summon.at) < partyInviteTTL {
				return fail("对方已有待处理召唤")
			}
			if w.instance || v.world == nil || v.world.instance || e.Dead || v.dead || petrified(e, now) {
				return fail("副本或异常状态不可召唤")
			}
			if reason := jumpBlock(v.world, v, u); reason != "" {
				return fail(reason)
			}
			v.summon = partyInvite{from: id, at: now}
			u.nextSummon = now.Add(time.Minute)
			b.push(k, 0, u.name+" 召唤你 · 30 秒内在好友录选择前往", "", nil)
			return fail("召唤已发出 · 30 秒有效")
		}
		if u.summon.from != k || token != summonToken(u.summon) || now.Sub(u.summon.at) >= partyInviteTTL {
			return fail("召唤已失效")
		}
		if action == "refuse" {
			u.summon = partyInvite{}
			b.push(k, 0, u.name+" 婉拒了召唤", "", nil)
			return fail("已婉拒")
		}
		if action != "travel" || now.Before(u.nextTravel) || petrified(e, now) {
			return fail("无法前往 · 传送冷却 60 秒")
		}
		if reason := jumpBlock(w, u, v); reason != "" {
			return fail(reason)
		}
		u.summon = partyInvite{}
		u.nextTravel = now.Add(time.Minute)
		b.push(k, 0, u.name+" 接受了召唤", "", nil)
		return v.world, v.x, v.y, "前往好友 · " + name
	}
	return fail("请选择在线好友")
}
