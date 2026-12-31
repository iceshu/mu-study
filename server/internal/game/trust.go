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

type TrustConfig struct {
	Fee, Minutes int
	ArenaExp     int `yaml:"arena_exp"`
}

func (c *Content) loadTrust(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	t := &c.Trust
	if err := readYAML(path, t); err != nil {
		return err
	}
	if t.Fee < 1 || t.Fee > 1000000 || t.Minutes < 1 || t.Minutes > 1440 || t.ArenaExp < 1 || t.ArenaExp > 1000000 {
		return fmt.Errorf("trust.yaml: invalid economy")
	}
	return nil
}

func (w *World) saveTrust(e *Entity, q proto.TrustRequest) string {
	if q.Mask < 0 || q.Mask > 7 {
		return msgBadPayload
	}
	if q.Mask != 0 && (w.content.Trust.Fee == 0 || q.Fee != w.content.Trust.Fee) {
		return "费用变更，请重新确认"
	}
	next := *e
	next.ach.Trust.Mask = q.Mask
	next.ach.Trust.Fee = w.content.Trust.Fee
	if err := w.persistBag(&next); err != nil {
		return "保存失败，请重试"
	}
	*e = next
	if q.Mask == 0 {
		return "已关闭离线托管"
	}
	return "已保存托管计划"
}

// Only bankOffline calls this. Keep the report and date even on an all-skipped
// day; changing a plan or reconnecting must not reopen today's settlement.
func (w *World) stageTrust(e *Entity, now time.Time) int {
	if w.content == nil || e.lastSeen <= 0 || e.Dead {
		return 0
	}
	c, t := w.content.Trust, e.ach.Trust
	day := dailyDate(now)
	if c.Fee == 0 || t.Mask == 0 || t.Day >= day || now.Unix()-e.lastSeen < int64(c.Minutes)*60 {
		return 0
	}
	completed := 0
	t.Day, t.Paid, t.Results = day, 0, [3]string{}
	for i := range t.Results {
		if t.Mask&(1<<i) == 0 {
			continue
		}
		if t.Fee != c.Fee {
			t.Results[i] = "费用变更，请重新保存"
			continue
		}
		if e.Gold < c.Fee {
			t.Results[i] = "金币不足"
			continue
		}
		next := *e
		next.Gold -= c.Fee
		msg, ok := w.stagePlan(&next, i, now)
		t.Results[i] = msg
		if ok {
			*e = next
			t.Paid += c.Fee
			completed++
		}
	}
	e.ach.Trust = t
	return completed
}

func (w *World) stagePlan(e *Entity, i int, now time.Time) (string, bool) {
	// Expired elite pass settlement sends mail; leave it to normal login sync.
	if i != 2 && w.passEnabled() && e.pass.Elite && e.pass.Season != passSeason(now) {
		return "等待通行证换季", false
	}
	switch i {
	case 0:
		if !w.dailyEnabled() {
			break
		}
		s := w.dailyState(e, now)
		slot := dailySlots["kill"]
		for _, task := range s.Tasks {
			if task.ID != slot+1 {
				continue
			}
			if task.Claimed {
				return "今日已领取", false
			}
			e.daily.Counts[slot] = task.Target
			res := w.stageDaily(e, proto.DailyClaim{Kind: "task", ID: task.ID, Date: s.Date}, now)
			return res.Msg, res.OK
		}
	case 1:
		if w.content.Arena.Band == 0 {
			break
		}
		if free, _ := e.arenaPrice(w.content.Arena, now); free == 0 {
			return "免费次数已用完", false
		}
		e.arenaUsage.Used++
		w.gainPass(e, now, "arena", 1)
		exp := w.content.Trust.ArenaExp
		w.applyExp(e, exp)
		return fmt.Sprintf("训练 1 次 · 经验 +%d", exp), true
	case 2:
		c := w.content.Tower
		if len(c.Bands) == 0 {
			break
		}
		e.towerPrice(c, now)
		return w.stageTowerSweep(e, c)
	}
	return "暂未开放", false
}

func (w *World) sendTrust(e *Entity, seq uint32, msg string) {
	c, t := w.content.Trust, e.ach.Trust
	w.send(e, proto.CmdS2CTrust, seq, map[string]any{"mask": t.Mask, "fee": c.Fee, "minutes": c.Minutes, "arenaExp": c.ArenaExp, "day": t.Day, "results": t.Results, "paid": t.Paid, "msg": msg})
}

func (w *World) onTrust(s *net.Session, f proto.Frame) {
	var q proto.TrustRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		q = proto.TrustRequest{}
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil || w.content == nil {
			return
		}
		msg := ""
		switch q.Action {
		case "info":
			if w.content.Trust.Fee == 0 {
				msg = "离线托管暂未开放"
			}
		case "season":
			board := w.countSeasonBoard(store.TrustSeason, w.content.TrustSeason, e.AccountID, time.Now())
			w.send(e, proto.CmdS2CTrust, f.Seq, map[string]any{"season": board})
			return
		case "save":
			msg = w.saveTrust(e, q)
		default:
			msg = msgBadPayload
		}
		w.sendTrust(e, f.Seq, msg)
	})
}
