package game

import (
	"encoding/json"
	"fmt"
	"math/rand/v2"
	"os"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type seasonBossConfig struct {
	Limit int
	Gold  []int
}

func (c *Content) loadSeasonBoss(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var a seasonBossConfig
	if err := readYAML(path, &a); err != nil {
		return err
	}
	g := a.Gold
	if a.Limit < 1 || a.Limit > 99 || len(g) != 3 || g[0] > 999999 || g[0] < g[1] || g[1] < g[2] || g[2] < 1 {
		return fmt.Errorf("seasonboss.yaml: expected limit 1..99 and three descending gold awards 1..999999")
	}
	c.SeasonBoss = a
	return nil
}

type seasonBossRequest struct {
	Action, Month string
	Used          int
}

func bossMonth(now time.Time) string { return now.In(shanghai).Format("2006-01") }

func (a seasonBossConfig) play(db *store.SQLiteStore, e *Entity, q seasonBossRequest, now time.Time) map[string]any {
	month := bossMonth(now)
	msg := ""
	base := 100 + min(99999, max(0, e.Atk, e.Matk))
	hit := 0
	switch {
	case q.Action == "info":
	case q.Action != "strike" || e.AccountID <= 0:
		msg = msgBadPayload
	case e.Dead:
		msg = "请先复活"
	case q.Month != month || q.Used < 0:
		msg = "赛季已更新，请刷新"
	case q.Used >= a.Limit:
		msg = "本月次数已用完"
	default:
		hit = base * (100 + rand.IntN(51)) / 100
	}
	rows, ok, err := db.SeasonBoss(month, e.AccountID, q.Used, hit)
	if err != nil {
		return map[string]any{"msg": "赛季数据暂不可用，请刷新"}
	}
	if ok {
		msg = fmt.Sprintf("本次伤害  %d", hit)
	} else if hit > 0 {
		msg = "进度已更新，请刷新"
	}
	top := []store.BossPlace{}
	var me store.BossPlace
	for _, p := range rows {
		if p.Rank <= 3 {
			top = append(top, p)
		}
		if p.ID == e.AccountID {
			me = p
		}
	}
	return map[string]any{"month": month, "limit": a.Limit, "base": base, "gold": a.Gold, "me": me, "top": top, "msg": msg}
}

func (w *World) onSeasonBoss(s *net.Session, f proto.Frame) {
	var q seasonBossRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil {
			return
		}
		state := map[string]any{"msg": "赛季首领暂未开放"}
		if db, ok := w.players.(*store.SQLiteStore); ok && w.realm != nil && w.content != nil && w.content.SeasonBoss.Limit > 0 {
			state = w.content.SeasonBoss.play(db, e, q, time.Now())
		}
		w.send(e, proto.CmdS2CSeasonBoss, f.Seq, state)
	})
}

func (r *Realm) settleSeasonBoss(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || c.SeasonBoss.Limit == 0 {
		return
	}
	sent, err := db.SettleSeasonBoss(bossMonth(now), func(month string, p store.BossPlace) store.MailDraft {
		return store.MailDraft{AccountID: p.ID, Title: fmt.Sprintf("赛季首领 · 第%d名", p.Rank), Body: fmt.Sprintf("%s 赛季最高伤害 %d，请查收排名奖励。", month, p.Damage), Attachments: []store.MailAttachment{{Gold: c.SeasonBoss.Gold[p.Rank-1]}}}
	})
	if err != nil {
		r.log.Error("season boss settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
