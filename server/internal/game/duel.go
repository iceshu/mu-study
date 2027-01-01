package game

import (
	"encoding/json"
	"fmt"
	"os"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type DuelConfig struct{ Seconds, Wager int }

func (c *Content) loadDuel(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	if err := readYAML(path, &c.Duel); err != nil {
		return err
	}
	d := c.Duel
	if d.Seconds < 5 || d.Seconds > 120 || d.Wager < 0 || d.Wager > 1000000 {
		return fmt.Errorf("duel.yaml: invalid seconds or wager")
	}
	return nil
}

// A shared invitation reserves neither gold nor stats. Acceptance checks both
// again on the world goroutine, then resolves without entering the PK pipeline.
type duelInvite struct {
	from, to *Entity
	token    int64
	gold     int
	until    time.Time
}

// Duels settle instantly. Keep only the latest public rounds per fighter,
// without stakes, records, invitation tokens or references to live entities.
type duelReplay struct {
	other int64
	until time.Time
	view  proto.DuelState
}

func (w *World) spectate(e, t *Entity, now time.Time) proto.DuelState {
	if !w.instance && w.tradeCheck(e, t) == "" && t.lastDuel != nil {
		r := t.lastDuel
		if now.Before(r.until) && !w.blocked(e.AccountID, r.other) {
			return r.view
		}
	}
	return proto.DuelState{Phase: "closed", Msg: "请靠近玩家（3 格内），仅可观看最近 60 秒的切磋"}
}

func (w *World) onDuel(sess *net.Session, f proto.Frame) {
	var q proto.DuelRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		if e := w.playerOf(sess); e != nil {
			w.duelAction(e, q, time.Now())
		}
	})
}
func (w *World) duelState(e, t *Entity, phase, msg string) proto.DuelState {
	s := proto.DuelState{Phase: phase, Msg: msg, Wins: e.duelWins, Losses: e.duelLosses}
	if t != nil {
		s.Target = t.ID
		s.Name = t.Name
	}
	if w.content != nil {
		s.Wager = w.content.Duel.Wager
	}
	return s
}
func (w *World) duelPending(e *Entity, now time.Time) {
	d := e.challenge
	s := w.duelState(e, d.from, "incoming", "")
	if e == d.from {
		s = w.duelState(e, d.to, "waiting", "")
	}
	s.Gold, s.Token, s.Seconds = d.gold, d.token, int(d.until.Sub(now).Seconds()+0.999)
	w.send(e, proto.CmdS2CDuel, 0, s)
}
func (w *World) closeDuel(e *Entity, msg string) {
	if e == nil || e.challenge == nil {
		return
	}
	d := e.challenge
	for _, p := range []*Entity{d.from, d.to} {
		p.challenge = nil
		w.send(p, proto.CmdS2CDuel, 0, w.duelState(p, nil, "closed", msg))
	}
}
func (w *World) tickDuels(now time.Time) {
	for _, id := range w.bySession {
		if e := w.entities[id]; e != nil && e.challenge != nil && !now.Before(e.challenge.until) {
			w.closeDuel(e, "切磋邀请已过期")
		}
	}
}
func (w *World) duelCheck(e, t *Entity, gold int) string {
	if w.instance || w.tradeCheck(e, t) != "" || e.AccountID == 0 || t.AccountID == 0 || e.AccountID == t.AccountID || w.trades[e.ID] != nil || w.trades[t.ID] != nil {
		return "请靠近可切磋的玩家（3 格内）"
	}
	if gold < 0 || (gold != 0 && gold != w.content.Duel.Wager) {
		return "赌金已变化，请重新邀请"
	}
	if e.Gold < gold || t.Gold < gold {
		return "双方金币不足以开战"
	}
	return ""
}
func (w *World) duelAction(e *Entity, q proto.DuelRequest, now time.Time) {
	// Board reads are independent of invitations, including their expiry/token.
	if q.Action == "season" {
		var board map[string]any
		if w.content != nil {
			board = w.duelSeasonBoard(e.AccountID, now)
		}
		w.send(e, proto.CmdS2CDuel, 0, map[string]any{"phase": "season", "season": board})
		return
	}
	reply := func(s proto.DuelState) { w.send(e, proto.CmdS2CDuel, 0, s) }
	fail := func(msg string) { reply(w.duelState(e, nil, "closed", msg)) }
	db, ok := w.players.(*store.SQLiteStore)
	if !ok || w.content == nil || w.content.Duel.Seconds == 0 {
		if e.challenge != nil {
			w.closeDuel(e, "切磋暂未开放")
		} else {
			fail("切磋暂未开放")
		}
		return
	}
	d := e.challenge
	if d == nil {
		if q.Action == "watch" {
			reply(w.spectate(e, w.entities[q.Target], now))
			return
		}
		if q.Action != "info" && q.Action != "invite" {
			fail("邀请已失效")
			return
		}
		t := w.entities[q.Target]
		if msg := w.duelCheck(e, t, q.Gold); msg != "" {
			fail(msg)
			return
		}
		if q.Action == "info" {
			reply(w.duelState(e, t, "setup", ""))
			return
		}
		if t.challenge != nil || now.Before(e.duelAfter) {
			fail("请稍后再邀请")
			return
		}
		d = &duelInvite{from: e, to: t, token: now.UnixMicro(), gold: q.Gold, until: now.Add(time.Duration(w.content.Duel.Seconds) * time.Second)}
		e.duelAfter = now.Add(5 * time.Second)
		e.challenge, t.challenge = d, d
		w.duelPending(e, now)
		w.duelPending(t, now)
		return
	}
	if !now.Before(d.until) {
		w.closeDuel(e, "切磋邀请已过期")
		return
	}
	if q.Token != d.token || q.Gold != d.gold {
		w.duelPending(e, now)
		return
	}
	if q.Action == "cancel" {
		w.closeDuel(e, "切磋已取消")
		return
	}
	if q.Action != "accept" || e != d.to {
		w.duelPending(e, now)
		return
	}
	a, b := d.from, d.to
	if w.entities[a.ID] != a || w.entities[b.ID] != b {
		w.closeDuel(e, "对方已离开")
		return
	}
	if msg := w.duelCheck(a, b, d.gold); msg != "" {
		w.closeDuel(e, msg)
		return
	}
	rounds, win := w.spar(a, b)
	lose := b
	if win == b {
		lose = a
	}
	x, y := w.snapshotPlayer(win), w.snapshotPlayer(lose)
	x.DuelWins++
	y.DuelLosses++
	x.Gold += d.gold
	y.Gold -= d.gold
	month := ""
	if len(w.content.DuelSeason) > 0 {
		month = raceMonth(now)
	}
	if err := db.SaveDuel(x, y, month); err != nil {
		w.log.Error("duel settlement", "err", err)
		w.closeDuel(e, "结算失败，未扣金币")
		return
	}
	win.duelWins, lose.duelLosses = x.DuelWins, y.DuelLosses
	win.Gold, lose.Gold = x.Gold, y.Gold
	for _, p := range []*Entity{a, b} {
		p.challenge = nil
		other := b
		if p == b {
			other = a
		}
		s := w.duelState(p, other, "loss", "")
		if p == win {
			s.Phase = "win"
		}
		s.Gold = d.gold
		for _, r := range rounds {
			if p == b {
				r[0], r[1] = r[1], r[0]
			}
			s.Rounds = append(s.Rounds, r)
		}
		p.lastDuel = &duelReplay{other: other.AccountID, until: now.Add(time.Minute), view: proto.DuelState{
			Phase: "watch", Fighter: p.Name, Name: other.Name, Winner: win.Name, Rounds: s.Rounds,
		}}
		if wait := p.duelAfter.Sub(now); wait > 0 {
			s.Cooldown = int((wait + time.Second - 1) / time.Second)
		}
		w.send(p, proto.CmdS2CDuel, 0, s)
		if d.gold > 0 {
			w.send(p, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(p))
		}
	}
}

// Simultaneous strikes; cap at 12 exchanges, compare remaining health
// fractions (including overkill), and roll only for an exact tie.
func (w *World) spar(a, b *Entity) ([][2]int, *Entity) {
	hit := func(p, t *Entity) int {
		return max(physicalDamage(p.DmgMin, p.Atk, 1, t.Def, nil), magicDamage(p.Matk, 1, t.Mdef))
	}
	x, y := max(1, a.MaxHP), max(1, b.MaxHP)
	rounds := [][2]int{{x, y}}
	for i := 0; i < 12 && x > 0 && y > 0; i++ {
		x -= hit(b, a)
		y -= hit(a, b)
		rounds = append(rounds, [2]int{max(0, x), max(0, y)})
	}
	diff := int64(x)*int64(rounds[0][1]) - int64(y)*int64(rounds[0][0])
	if diff > 0 || diff == 0 && w.rollIntn(2) == 0 {
		return rounds, a
	}
	return rounds, b
}
