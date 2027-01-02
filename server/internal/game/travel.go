package game

import (
	"encoding/json"
	"fmt"
	"os"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

type TravelRules struct {
	Gold        int `yaml:"gold"`
	CooldownSec int `yaml:"cooldownSec"`
}

func (c *Content) loadTravel(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var rules TravelRules
	if err := readYAML(path, &rules); err != nil {
		return err
	}
	if rules.Gold < 1 || rules.Gold > 100000000 || rules.CooldownSec < 1 || rules.CooldownSec > 86400 {
		return fmt.Errorf("%s: gold must be 1..100000000 and cooldownSec 1..86400", path)
	}
	c.Travel = rules
	return nil
}

func (w *World) onTravel(sess *net.Session, f proto.Frame) {
	var req proto.TravelReq
	bad := json.Unmarshal(f.Payload, &req) != nil
	seq := f.Seq
	w.post(func(w *World) {
		e := w.playerOf(sess)
		if bad || e == nil {
			_ = sess.Send(proto.CmdS2CTravel, seq, proto.Travel{Msg: msgBadPayload})
			return
		}
		res, to := w.travel(e, req.MapID, time.Now().UnixMilli())
		_ = sess.Send(proto.CmdS2CTravel, seq, res)
		if to != nil {
			x, y := to.terrain.Spawn()
			w.transfer(e, to, x, y)
		}
	})
}

// Derive passes from persisted turn-ins, including those before the update.
// A pass is not a visit and must not grant exploration credit.
func (w *World) travelUnlocked(e *Entity, id string) bool {
	if e.codex.Maps[id] {
		return true
	}
	for qid, st := range e.Quests {
		if st != nil && st.Done && w.content.Quests[qid].TravelUnlock == id {
			return true
		}
	}
	return false
}

// The world loop serializes validation, payment and handoff.
func (w *World) travel(e *Entity, id string, now int64) (proto.Travel, *World) {
	out := proto.Travel{Gold: e.Gold, Points: []proto.TravelPoint{}}
	if w.content == nil || w.content.Travel.CooldownSec == 0 || w.realm == nil {
		out.Msg = "快速旅行未开放"
		return out, nil
	}
	if w.instance {
		out.Msg = msgInEvent
		return out, nil
	}
	rules := w.content.Travel
	out.CooldownSec = rules.CooldownSec
	out.Remaining = max(0, (e.travelReadyMS-now+999)/1000)
	if id != "" {
		to, msg := w.sharedDestination(e, id)
		switch {
		case msg != "":
			out.Msg = msg
		case !w.travelUnlocked(e, id):
			out.Msg = "请先到访该地图"
		case now < e.travelReadyMS:
			out.Msg = "快速旅行冷却中"
		case e.Gold < rules.Gold:
			out.Msg = msgNotEnoughGold
		default:
			e.Gold -= rules.Gold
			e.travelReadyMS = now + int64(rules.CooldownSec)*1000
			e.dirty = true
			out.Gold = e.Gold
			out.Remaining = int64(rules.CooldownSec)
			out.Moved = true
			return out, to
		}
	}
	for _, p := range w.realm.teleportTargets("") {
		p.Fee = rules.Gold
		point := proto.TravelPoint{Teleport: p, Unlocked: w.travelUnlocked(e, p.MapID), Current: p.MapID == w.mapID}
		if dest := w.realm.World(p.MapID); dest != nil {
			point.SpawnSafe = dest.inSafeZone(dest.terrain.Spawn())
		}
		out.Points = append(out.Points, point)
	}
	return out, nil
}
