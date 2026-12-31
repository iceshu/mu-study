package game

import (
	"encoding/json"
	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
	"time"
)

func LoadWallRules(path string) (store.WallRules, error) {
	var r store.WallRules
	if err := readYAML(path, &r); err != nil {
		return r, err
	}
	return r, r.Validate()
}

func (w *World) onWall(sess *net.Session, f proto.Frame) {
	var q store.WallRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		_ = sess.Send(proto.CmdS2CWall, f.Seq, map[string]string{"msg": msgBadPayload})
		return
	}
	w.post(func(w *World) {
		var reply any = map[string]string{"msg": "当前无法操作"}
		defer func() { _ = sess.Send(proto.CmdS2CWall, f.Seq, reply) }()
		e, r := w.playerOf(sess), w.realm
		if e == nil || r == nil || r.wall.PostGold == 0 {
			return
		}
		now := time.Now().In(shanghai)
		var awards []int
		if w.content != nil {
			awards = w.content.WallSeason
		}
		if q.Action == "season" {
			reply = map[string]any{"season": w.countSeasonBoard(store.WallSeason, awards, e.AccountID, now)}
			return
		}
		if q.Action != "info" && (e.Dead || w.trades[e.ID] != nil) {
			return
		}
		state, gold, err := r.marketDB.Wall(r.wall, q, w.snapshotPlayer(e), now, len(awards) > 0)
		if err != nil {
			w.log.Error("wall", "err", err)
			return
		}
		if e.Gold != gold {
			e.Gold = gold
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
		reply = state
	})
}
