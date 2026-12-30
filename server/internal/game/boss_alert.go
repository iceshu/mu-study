package game

import (
	"context"
	"encoding/json"
	"fmt"
	"os"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func (c *Content) loadBossAlert(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg struct {
		WarningSec int `yaml:"warningSec"`
	}
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if cfg.WarningSec < 1 || cfg.WarningSec > 3600 {
		return fmt.Errorf("%s: warningSec must be 1..3600", path)
	}
	c.BossAlertSec = cfg.WarningSec
	return nil
}

func (w *World) onBossAlert(sess *net.Session, f proto.Frame) {
	var req proto.BossAlertReq
	bad := json.Unmarshal(f.Payload, &req) != nil || (req.ID == "") != (req.Enabled == nil)
	seq := f.Seq
	w.post(func(w *World) {
		res := proto.BossAlerts{IDs: []string{}}
		e := w.playerOf(sess)
		switch {
		case bad:
			res.Msg = msgBadPayload
		case e == nil:
			res.Msg = msgNotInGame
		case w.content != nil && w.content.BossAlertSec > 0:
			res = w.realm.bossAlerts(e.AccountID, w.content.BossAlertSec, req)
		}
		_ = sess.Send(proto.CmdS2CBossAlert, seq, res)
	})
}

func (r *Realm) bossAlerts(id int64, sec int, req proto.BossAlertReq) proto.BossAlerts {
	res := proto.BossAlerts{IDs: []string{}}
	db, ok := r.mailStore().(*store.SQLiteStore)
	if !ok {
		res.Msg = msgMailNoStore
		return res
	}
	if req.Enabled != nil {
		r.schedule.mu.Lock()
		_, known := r.schedule.rows[req.ID]
		r.schedule.mu.Unlock()
		if !known {
			res.Msg = "首领不存在"
		} else if err := db.SetBossAlert(id, req.ID, *req.Enabled); err != nil {
			res.Msg = "订阅更新失败"
		}
	}
	ids, err := db.BossAlerts(id)
	if err != nil {
		res.Msg = "订阅读取失败"
		return res
	}
	res.WarningSec, res.IDs = sec, ids
	return res
}

type bossWarnings struct {
	nextPoll  time.Time
	deadlines map[string]int64
}

// A schedule can be published many times for the same spawn. Only the shared
// default world polls it; never hold the schedule lock during SQLite I/O.
func (r *Realm) tickBossAlerts(now time.Time, sec int) {
	b := &r.warnings
	if now.Before(b.nextPoll) {
		return
	}
	b.nextPoll = now.Add(time.Second)
	db, ok := r.mails.(*store.SQLiteStore)
	if !ok {
		return
	}
	if b.deadlines == nil {
		b.deadlines = make(map[string]int64)
	}
	for _, row := range r.schedule.snapshot("").Bosses {
		left := row.NextMS - now.UnixMilli()
		if row.Alive || left <= 0 || left > int64(sec)*1000 || b.deadlines[row.ID] == row.NextMS {
			continue
		}
		ids, err := db.BossSubscribers(row.ID)
		if err != nil {
			r.log.Warn("boss subscribers", "err", err)
			continue
		}
		b.deadlines[row.ID] = row.NextMS
		seconds := (left + 999) / 1000
		eta := fmt.Sprintf("%d 秒", seconds)
		if seconds%60 == 0 {
			eta = fmt.Sprintf("%d 分钟", seconds/60)
		}
		text := fmt.Sprintf("%s 将于 %s后在%s (%d, %d) 刷新", row.Name, eta, row.MapName, row.X, row.Y)
		for _, id := range ids {
			r.deliverBossAlert(id, row, text)
		}
	}
}

func (r *Realm) deliverBossAlert(id int64, row proto.BossRow, text string) {
	mail := func() {
		body := fmt.Sprintf("%s 预计于 %s（北京时间）在%s (%d, %d) 刷新。", row.Name, time.UnixMilli(row.NextMS).In(shanghai).Format("01-02 15:04:05"), row.MapName, row.X, row.Y)
		if _, err := r.mails.InsertMail(context.Background(), store.MailDraft{AccountID: id, Sender: "系统", Title: "刷新提醒 · " + row.Name, Body: body}); err != nil {
			r.log.Warn("boss alert mail", "character", id, "err", err)
		}
	}
	if sid, online := r.activeCharacters.Load(id); online {
		session := sid.(string)
		r.mu.Lock()
		dest := r.route[session]
		r.mu.Unlock()
		if dest != nil {
			dest.post(func(w *World) {
				e := w.entities[w.bySession[session]]
				if e == nil || e.AccountID != id || e.sess.Send(proto.CmdS2CSysNotice, 0, proto.SysNotice{Text: text, Kind: "event"}) != nil {
					mail()
				}
			})
			return
		}
	}
	mail()
}
