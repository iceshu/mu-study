package game

import (
	"context"
	"mirserver/internal/proto"
	"sort"
	"time"
)

// World-loop owned, local to the map where the leader posted.
type guildRecruit struct {
	leader int64
	until  time.Time
}

func (w *World) recruitRow(id int64, now time.Time) (proto.GuildRecruit, bool) {
	ad := w.recruits[id]
	leader := w.entities[ad.leader]
	if leader == nil || !now.Before(ad.until) {
		delete(w.recruits, id)
		return proto.GuildRecruit{}, false
	}
	b := w.realm.guilds
	g, err := b.db.GetGuild(context.Background(), id)
	if err != nil || g.LeaderAccountID != leader.AccountID {
		delete(w.recruits, id)
		return proto.GuildRecruit{}, false
	}
	n, err := b.db.CountMembers(context.Background(), id)
	if err != nil {
		return proto.GuildRecruit{}, false
	}
	level, _, _ := guildLevel(g.Exp, b.cfg)
	return proto.GuildRecruit{ID: id, Name: g.Name, Leader: leader.Name, Level: level, Count: n, Capacity: memberCap(b.cfg, level)}, true
}

func (w *World) recruitBoard(e *Entity, now time.Time) []proto.GuildRecruit {
	var rows []proto.GuildRecruit
	for id := range w.recruits {
		if row, ok := w.recruitRow(id, now); ok && row.Count < row.Capacity && !w.blocked(e.AccountID, w.entities[w.recruits[id].leader].AccountID) {
			rows = append(rows, row)
		}
	}
	sort.Slice(rows, func(i, j int) bool { return rows[i].ID < rows[j].ID })
	return rows
}

func (w *World) recruitAction(e *Entity, action string, id int64, now time.Time) string {
	if w.instance || id <= 0 {
		return "当前无法招募"
	}
	switch action {
	case "open", "close":
		g, err := w.realm.guilds.db.GetGuild(context.Background(), id)
		if err != nil || g.LeaderAccountID != e.AccountID {
			return "仅盟主可管理招募"
		}
		if action == "close" {
			delete(w.recruits, id)
			return msgOK
		}
		if w.recruits == nil {
			w.recruits = make(map[int64]guildRecruit)
		}
		w.recruits[id] = guildRecruit{e.ID, now.Add(5 * time.Minute)}
		return msgOK
	case "join":
		row, ok := w.recruitRow(id, now)
		if !ok || row.Count >= row.Capacity || w.blocked(e.AccountID, w.entities[w.recruits[id].leader].AccountID) {
			return "招募已结束或人数已满"
		}
		return w.joinGuild(e, id)
	default:
		return msgBadPayload
	}
}
