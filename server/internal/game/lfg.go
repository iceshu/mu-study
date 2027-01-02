package game

import (
	"encoding/json"
	"fmt"
	"os"
	"slices"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

type lfgConfig struct {
	TTL        int      `yaml:"ttl"`
	Activities []string `yaml:"activities"`
}

func (c *Content) loadLFG(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg lfgConfig
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if cfg.TTL < 30 || cfg.TTL > 3600 || len(cfg.Activities) == 0 {
		return fmt.Errorf("lfg.yaml: invalid ttl or activities")
	}
	for i, a := range cfg.Activities {
		if a == "" || slices.Contains(cfg.Activities[:i], a) {
			return fmt.Errorf("lfg.yaml: invalid activity %q", a)
		}
	}
	c.lfg = cfg
	return nil
}

// The world loop owns the board. Invites can survive map changes, so
// invalidate their shared deadline under the realm party lock.
type lfgEntry struct {
	id, owner      int64
	activity, need string
	minLevel       int
	queued, auto   bool
	until          time.Time
}

func (w *World) removeLFG(id int64) {
	for i, l := range w.lfg {
		if l.owner == id {
			w.realm.parties.mu.Lock()
			l.until = time.Time{}
			w.realm.parties.mu.Unlock()
			w.lfg = slices.Delete(w.lfg, i, i+1)
			return
		}
	}
}

func (w *World) pruneLFG(now time.Time) {
	if len(w.lfg) == 0 {
		return
	}
	b := w.realm.parties
	b.mu.Lock()
	defer b.mu.Unlock()
	w.lfg = slices.DeleteFunc(w.lfg, func(l *lfgEntry) bool {
		e := w.entities[l.owner]
		if e != nil && now.Before(l.until) {
			p := b.byAccount[e.AccountID]
			if p == nil || (!l.queued && p.leader == e.AccountID && len(p.members) < partyMax) {
				return false
			}
		}
		l.until = time.Time{}
		return true
	})
}

func (l *lfgEntry) capacity() int {
	if l.activity == "组队副本" {
		return 5
	}
	return partyMax
}

func (w *World) matchLevel(l *lfgEntry, seeker *Entity) bool {
	leader := w.entities[l.owner]
	if leader == nil || leader.Dead || seeker.Dead || leader.Level-seeker.Level > 10 || seeker.Level-leader.Level > 10 {
		return false
	}
	return true
}

func (w *World) lfgInvite(l *lfgEntry, to *Entity, now time.Time, direct bool) string {
	from := w.entities[l.owner]
	if from == nil || from == to || !now.Before(l.until) || w.blocked(from.AccountID, to.AccountID) {
		return "无法加入该队伍"
	}
	if l.need != "" && raidRole(to.Class) != l.need {
		return "职业不符合招募职责"
	}
	if to.Level < l.minLevel {
		return "未达到招募等级"
	}
	b := w.realm.parties
	b.mu.Lock()
	defer b.mu.Unlock()
	if b.byAccount[to.AccountID] != nil {
		return "已在队伍中"
	}
	if p := b.byAccount[from.AccountID]; p != nil && (p.leader != from.AccountID || len(p.members) >= partyMax || (direct && len(p.members) >= l.capacity())) {
		return "队伍不可用"
	}
	if inv, ok := b.invites[to.AccountID]; ok && now.Sub(inv.at) <= partyInviteTTL && (inv.listing == nil || now.Before(inv.listing.until)) {
		return "请先处理已有邀请"
	}
	b.invites[to.AccountID] = partyInvite{from: from.AccountID, at: now, listing: l}
	if direct {
		return b.acceptLocked(to, from, w.mapID, now)
	}
	w.send(to, proto.CmdS2CPartyInvite, 0, proto.PartyInvite{FromID: from.ID, FromName: from.Name})
	return ""
}

func (w *World) lfgAction(e *Entity, r proto.LFGReq, now time.Time) string {
	switch r.Action {
	case "view":
		return ""
	case "cancel":
		w.removeLFG(e.ID)
		return ""
	case "join":
		for _, l := range w.lfg {
			if l.id == r.ID && !l.queued {
				if err := w.lfgInvite(l, e, now, r.Direct); err != "" {
					return err
				}
				w.removeLFG(e.ID)
				return ""
			}
		}
		return "招募已结束"
	case "post", "queue":
	default:
		return "无效操作"
	}
	cfg := w.content.lfg
	queued := r.Action == "queue"
	if r.Activity == "团队副本" && w.mailStore() != nil {
		if msg := w.raidGate(e.AccountID, now); msg != "" {
			return msg
		}
	}
	if !slices.Contains(cfg.Activities, r.Activity) {
		return "请选择活动"
	}
	if r.Need != "" && (queued || (r.Activity != "组队副本" && r.Activity != "团队副本") || (r.Need != "tank" && r.Need != "healer" && r.Need != "dps")) {
		return "无效招募职责"
	}
	if queued {
		r.MinLevel = 1
	}
	if r.MinLevel < 1 || r.MinLevel > e.Level {
		return "最低等级不能超过自身等级"
	}
	members := w.realm.parties.members(e.AccountID)
	if len(members) > 0 && (queued || members[0] != e.AccountID || len(members) >= partyMax) {
		return "仅单人可匹配，队长可招募未满队伍"
	}
	w.removeLFG(e.ID)
	entry := &lfgEntry{need: r.Need, auto: queued && r.Direct, id: w.realm.lfgSerial.Add(1), owner: e.ID, activity: r.Activity, minLevel: r.MinLevel, queued: queued, until: now.Add(time.Duration(cfg.TTL) * time.Second)}
	// FIFO. Two solo seekers form a public listing with the first as leader.
	if queued {
		for _, l := range w.lfg {
			if l.activity != r.Activity || (l.queued && l.auto != r.Direct) || (r.Direct && !w.matchLevel(l, e)) {
				continue
			}
			if w.lfgInvite(l, e, now, r.Direct) == "" {
				if l.queued {
					l.queued = false
					w.pushLFG(w.entities[l.owner], now)
				}
				return ""
			}
		}
	}
	w.lfg = append(w.lfg, entry)
	if !queued {
		slots := partyMax - max(1, len(members))
		for _, l := range slices.Clone(w.lfg) {
			if l.queued && l.activity == r.Activity && (!l.auto || w.matchLevel(entry, w.entities[l.owner])) && w.lfgInvite(entry, w.entities[l.owner], now, l.auto) == "" {
				w.removeLFG(l.owner)
				w.pushLFG(w.entities[l.owner], now)
				slots--
				if slots == 0 {
					break
				}
			}
		}
	}
	return ""
}

func (w *World) pushLFG(e *Entity, now time.Time) {
	w.send(e, proto.CmdS2CLFG, 0, w.lfgState(e, now, ""))
}

func (w *World) lfgState(e *Entity, now time.Time, msg string) proto.LFGState {
	s := proto.LFGState{Role: raidRole(e.Class), OK: msg == "", Msg: msg, Activities: w.content.lfg.Activities, Capacity: partyMax, Rows: []proto.LFGRow{}}
	for _, l := range w.lfg {
		seconds := int((l.until.Sub(now) + time.Second - 1) / time.Second)
		mine := l.owner == e.ID
		if l.queued {
			if mine {
				s.Queue = l.activity
				s.Seconds = seconds
			}
			continue
		}
		p := w.entities[l.owner]
		s.Rows = append(s.Rows, proto.LFGRow{Need: l.need, Capacity: l.capacity(), Class: p.Class, ID: l.id, Name: p.Name, Level: p.Level, Activity: l.activity, MinLevel: l.minLevel, Count: max(1, len(w.realm.parties.members(p.AccountID))), Seconds: seconds, Mine: mine})
	}
	return s
}

func (w *World) handleLFG(e *Entity, r proto.LFGReq, now time.Time) proto.LFGState {
	if e == nil || w.realm == nil || w.instance || w.content == nil || w.content.lfg.TTL == 0 {
		return proto.LFGState{Msg: "当前地图无法招募"}
	}
	w.pruneLFG(now)
	msg := w.lfgAction(e, r, now)
	if msg == "" {
		w.pruneLFG(now)
	}
	return w.lfgState(e, now, msg)
}

func (w *World) onLFG(sess *net.Session, f proto.Frame) {
	var r proto.LFGReq
	if json.Unmarshal(f.Payload, &r) != nil {
		_ = sess.Send(proto.CmdS2CLFG, f.Seq, proto.LFGState{Msg: msgBadPayload})
		return
	}
	w.post(func(w *World) { _ = sess.Send(proto.CmdS2CLFG, f.Seq, w.handleLFG(w.playerOf(sess), r, time.Now())) })
}
