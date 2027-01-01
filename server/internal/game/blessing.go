package game

import (
	"context"
	"encoding/json"
	"fmt"
	"os"
	"sync"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type blessingStage struct {
	Water int `json:"water"`
	Exp   int `json:"exp"`
}
type blessingConfig struct {
	Limit  int
	Stages []blessingStage
}

func (c *Content) loadBlessing(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var a blessingConfig
	if err := readYAML(path, &a); err != nil {
		return err
	}
	if a.Limit < 1 || a.Limit > 99 || len(a.Stages) < 2 || len(a.Stages) > 4 {
		return fmt.Errorf("blessing.yaml: expected limit 1..99 and 2..4 stages")
	}
	var prev blessingStage
	for _, s := range a.Stages {
		if s.Water <= prev.Water || s.Water > 99999 || s.Exp <= prev.Exp || s.Exp > 100 {
			return fmt.Errorf("blessing.yaml: stages require increasing water 1..99999 and exp 1..100")
		}
		prev = s
	}
	c.Blessing = a
	return nil
}

func (a blessingConfig) stage(total int) (level, bonus int) {
	for i, s := range a.Stages {
		if total < s.Water {
			break
		}
		level, bonus = i+1, s.Exp
	}
	return
}

// Shared by all world actors. Only publish a watering after its row commits.
type blessingTree struct {
	mu    sync.RWMutex
	db    *store.SQLiteStore
	day   string
	used  map[int64]int
	total int
}

func (b *blessingTree) load(db *store.SQLiteStore, day string) error {
	counts, err := db.BlessingWater(context.Background(), day)
	if err != nil {
		return err
	}
	b.db, b.day, b.used, b.total = db, day, counts, 0
	for _, n := range counts {
		b.total += n
	}
	return nil
}

type blessingRequest struct {
	Action, Day string
	Used        int
}

func (b *blessingTree) state(a blessingConfig, e *Entity, q blessingRequest, now time.Time) map[string]any {
	b.mu.Lock()
	defer b.mu.Unlock()
	day := dailyDate(now)
	if day > b.day {
		b.day, b.total, b.used = day, 0, make(map[int64]int)
	}
	id := e.AccountID
	used := b.used[id]
	level, bonus := a.stage(b.total)
	msg := ""
	switch {
	case q.Action == "info":
	case q.Action != "water" || id <= 0:
		msg = msgBadPayload
	case e.Dead:
		msg = "请先复活"
	case q.Day != b.day || day != b.day || q.Used != used:
		msg = "进度已更新，请重新浇灌"
	case level == len(a.Stages):
		msg = "祝福之树已满阶"
	case used >= a.Limit:
		msg = "今日次数已用完"
	case b.db != nil && b.db.SaveBlessingWater(context.Background(), day, id, used+1) != nil:
		msg = "保存失败，请重试"
	default:
		used++
		b.used[id] = used
		b.total++
		old := level
		level, bonus = a.stage(b.total)
		msg = "浇灌成功 · 全服进度 +1"
		if level > old {
			msg = fmt.Sprintf("祝福之树升至 %d 阶！全服击杀经验 +%d%%", level, bonus)
		}
	}
	local := now.In(shanghai)
	return map[string]any{
		"day": b.day, "used": used, "limit": a.Limit, "total": b.total,
		"level": level, "bonus": bonus, "stages": a.Stages, "msg": msg,
		"resetIn": 86400 - local.Hour()*3600 - local.Minute()*60 - local.Second(),
	}
}

func (w *World) onBlessing(s *net.Session, f proto.Frame) {
	var q blessingRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil {
			return
		}
		state := map[string]any{"msg": "祝福之树暂未开放"}
		if w.realm != nil && w.content != nil && len(w.content.Blessing.Stages) > 0 {
			state = w.realm.blessing.state(w.content.Blessing, e, q, time.Now())
		}
		w.send(e, proto.CmdS2CBlessing, f.Seq, state)
	})
}

func (w *World) blessedExp(exp int) int {
	if w.realm == nil || w.content == nil || len(w.content.Blessing.Stages) == 0 {
		return exp
	}
	b := &w.realm.blessing
	b.mu.RLock()
	defer b.mu.RUnlock()
	if b.day != dailyDate(time.Now()) {
		return exp
	}
	_, bonus := w.content.Blessing.stage(b.total)
	return exp + exp*bonus/100
}
