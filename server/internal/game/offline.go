package game

import (
	"context"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

// Model an active minute as 10 normal kills (6s each), averaging 6L-4
// XP and 5L+5 gold per kill (L1 spider: 2/10; L10: 56/55, close to
// Lorencia's 52/58). Offline earns 40%: 24L-16 XP and 20L+20 gold/min.
// This is a tuning baseline, not a simulation of map, gear or streaks.
func offlineEarnings(lastSeen int64, now time.Time, level int) store.OfflineEarnings {
	minutes := (now.Unix() - lastSeen) / 60
	if lastSeen <= 0 || minutes < 10 {
		return store.OfflineEarnings{}
	}
	n := int(min(minutes, 12*60))
	l := max(level, 1)
	return store.OfflineEarnings{Minutes: n, Exp: n * (24*l - 16), Gold: n * (20*l + 20), Capped: minutes >= 720}
}

func offlineSummary(p store.OfflineEarnings, previousMinutes int) proto.OfflineSummary {
	return proto.OfflineSummary{
		SessionMinutes: p.Minutes - previousMinutes,
		Minutes:        p.Minutes, Exp: p.Exp, Gold: p.Gold, Capped: p.Capped,
	}
}

// Only real logins bank time, never map arrivals. Checkpoint the new
// last_seen and balance together before exposing either to the session.
func (w *World) bankOffline(e *Entity, now time.Time) error {
	gain := offlineEarnings(e.lastSeen, now, e.Level)
	p := e.pendingOffline
	p.Minutes += gain.Minutes
	p.Exp += gain.Exp
	p.Gold += gain.Gold
	p.Capped = p.Capped || gain.Capped
	next := *e
	w.recordLogin(&next, now)
	completed := w.stageTrust(&next, now)
	data := w.snapshotPlayer(&next)
	data.Pending, data.LastSeen = p, now.Unix()
	if w.comebackEligible(e, now) {
		data.Achievements.ComebackStart = now.Unix()
		data.Achievements.ComebackClaims = 0
	}
	var err error
	if db, ok := w.players.(*store.SQLiteStore); ok && completed > 0 && len(w.content.TrustSeason) > 0 {
		err = db.SaveTrustCompletion(data, raceMonth(now), completed)
	} else {
		err = w.players.SavePlayer(context.Background(), data)
	}
	if err != nil {
		return err
	}
	*e = next
	e.ach = data.Achievements
	e.pendingOffline, e.lastSeen = p, data.LastSeen
	return nil
}

func (w *World) onOfflineClaim(sess *net.Session, f proto.Frame) {
	w.post(func(w *World) {
		e := w.playerBySession(sess.ID())
		res := w.claimOffline(e)
		_ = sess.Send(proto.CmdS2COfflineClaimResult, f.Seq, res)
		if res.OK {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
	})
}

func (w *World) claimOffline(e *Entity) proto.OfflineClaimResult {
	switch {
	case e == nil || e.Kind != "player":
		return proto.OfflineClaimResult{Msg: msgNotInGame}
	case e.pendingOffline.Minutes == 0:
		return proto.OfflineClaimResult{Msg: "没有可领取的离线收益"}
	case e.Dead || w.trades[e.ID] != nil:
		return proto.OfflineClaimResult{Msg: "请复活或结束交易后再领取"}
	}
	// The world serializes requests; one SQLite upsert commits the grant
	// and consumed balance. Don't publish changed stats on a failed write.
	next := *e
	if !w.stageOffline(&next) {
		return proto.OfflineClaimResult{Msg: "金币已达上限"}
	}
	leveled := next.Level > e.Level
	if err := w.persistBag(&next); err != nil {
		return proto.OfflineClaimResult{Msg: "保存失败，请重试"}
	}
	*e = next
	w.sendExpGain(e, leveled)
	return proto.OfflineClaimResult{OK: true, Msg: msgOK}
}

func (w *World) stageOffline(next *Entity) bool {
	off := next.pendingOffline
	gold, ok := addGold(next.Gold, off.Gold)
	if !ok {
		return false
	}
	next.Gold = gold
	next.ach.Earned += off.Gold
	w.applyExp(next, off.Exp)
	next.pendingOffline = store.OfflineEarnings{}
	return true
}
