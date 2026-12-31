package game

import (
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"time"

	"gopkg.in/yaml.v3"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func LoadPacketRules(path string) (store.PacketRules, error) {
	var r store.PacketRules
	b, err := os.ReadFile(path)
	if err != nil {
		return r, err
	}
	if err = yaml.Unmarshal(b, &r); err != nil {
		return r, err
	}
	if r.MinLevel < 1 || r.MaxGold < 1 || r.MaxGold > 1e9 || r.MaxCount < 1 || r.MaxCount > 100 || r.DailySend < 1 || r.DailyClaim < 1 || r.Minutes < 1 || r.Minutes > 10080 {
		return r, errors.New("invalid redpacket config")
	}
	return r, nil
}

func (w *World) onRedPacket(sess *net.Session, f proto.Frame) {
	var q store.PacketRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		_ = sess.Send(proto.CmdS2CRedPacket, f.Seq, map[string]string{"msg": msgBadPayload})
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(sess)
		r := w.realm
		reply := map[string]any{"action": q.Action, "msg": "当前无法操作", "id": q.ID}
		defer func() { _ = sess.Send(proto.CmdS2CRedPacket, f.Seq, reply) }()
		if e == nil || r == nil || r.packets.MinLevel == 0 {
			return
		}
		now := time.Now()
		var awards []int
		if w.content != nil {
			awards = w.content.PacketSeason
		}
		if q.Action == "season" {
			reply = map[string]any{"season": w.countSeasonBoard(store.PacketSeason, awards, e.AccountID, now)}
			return
		}
		if q.Action == "rules" {
			reply["rules"] = r.packets
			reply["msg"] = ""
			return
		}
		if q.Action != "info" && (e.Dead || w.trades[e.ID] != nil) {
			return
		}
		month := ""
		if len(awards) > 0 {
			month = raceMonth(now)
		}
		p, gold, err := r.marketDB.RedPacket(r.packets, q, w.snapshotPlayer(e), now, month)
		if err != nil {
			var userErr store.PacketError
			if errors.As(err, &userErr) {
				reply["msg"] = err.Error()
			} else {
				w.log.Error("red packet", "err", err)
			}
			return
		}
		if q.Action != "info" {
			e.Gold = gold
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
		reply["packet"] = p
		reply["msg"] = ""
		if q.Action == "send" {
			msg := proto.ChatMsg{PacketID: p.ID, Channel: q.Channel, FromID: e.ID, FromName: e.Name, Text: fmt.Sprintf("%s 发出拼手气红包 · %d 金币 / %d 份", e.Name, p.Total, p.Count)}
			if p.Guild != 0 {
				r.guilds.broadcastChat(p.Guild, msg, r.friends.exclusions(e.AccountID))
			} else {
				w.broadcastChat(e, msg)
			}
		}
	})
}
