package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type bossRushConfig struct {
	Target int
	Gold   []int
}

func (c *Content) loadBossRush(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var a bossRushConfig
	if err := readYAML(path, &a); err != nil {
		return err
	}
	g := a.Gold
	if !validSpeedGold(g) {
		return fmt.Errorf("bossrush.yaml: expected three descending gold awards 1..1000000")
	}
	for _, s := range c.Spawns {
		if s.TplID == a.Target && c.Monsters[a.Target].Boss {
			c.BossRush = a
			return nil
		}
	}
	return fmt.Errorf("bossrush.yaml: %d is not a spawned boss", a.Target)
}

// A full heal (including leash reset) starts a new attempt. A second
// damage source invalidates the whole attempt, not just the killing blow.
func (w *World) rushHit(src, mob *Entity, amount int, now time.Time) {
	var id int64
	if src != nil && src.Kind == "player" {
		id = src.AccountID
	}
	if mob.HP == mob.MaxHP {
		mob.rushStart = now
		mob.rushOwner = id
	}
	if mob.rushOwner != id {
		mob.rushOwner = 0
	}
	if id <= 0 || mob.rushOwner != id || amount < mob.HP || now.Before(mob.rushStart) {
		return
	}
	if db, ok := w.players.(*store.SQLiteStore); ok {
		ms := max(int64(1), now.Sub(mob.rushStart).Milliseconds())
		if err := db.RecordRush(store.BossRush, dailyDate(hallMonday(now)), ms, id); err != nil {
			w.log.Error("record boss rush", "err", err)
		}
	}
}

func (w *World) rushBoard(id int64, now time.Time) map[string]any {
	db, ok := w.players.(*store.SQLiteStore)
	if !ok || w.content == nil || w.content.BossRush.Target == 0 {
		return map[string]any{"msg": "首领竞速暂未开放"}
	}
	a := w.content.BossRush
	b := speedBoard(db, store.BossRush, a.Gold, id, now)
	b["tplId"], b["boss"] = a.Target, w.content.Monsters[a.Target].Name
	return b
}

func speedBoard(db *store.SQLiteStore, event store.SpeedEvent, gold []int, id int64, now time.Time) map[string]any {
	week := dailyDate(hallMonday(now))
	rows, err := db.RushBoard(event, week, id)
	if err != nil {
		return map[string]any{"msg": "榜单暂不可用，请刷新"}
	}
	top := []store.RushPlace{}
	var me store.RushPlace
	for _, p := range rows {
		if p.Rank <= 3 {
			top = append(top, p)
		}
		if p.ID == id {
			me = p
		}
	}
	return map[string]any{"week": week, "gold": gold, "top": top, "me": me}
}

func (w *World) onBossRush(s *net.Session, f proto.Frame) {
	w.post(func(w *World) {
		if e := w.playerOf(s); e != nil {
			w.send(e, proto.CmdS2CBossRush, f.Seq, w.rushBoard(e.AccountID, time.Now()))
		}
	})
}

func (r *Realm) settleRush(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || c.BossRush.Target == 0 {
		return
	}
	r.settleSpeed(db, store.BossRush, "首领竞速", c.BossRush.Gold, now)
}

func (r *Realm) settleSpeed(db *store.SQLiteStore, event store.SpeedEvent, title string, gold []int, now time.Time) {
	sent, err := db.SettleRush(event, dailyDate(hallMonday(now)), func(week string, p store.RushPlace) store.MailDraft {
		return store.MailDraft{AccountID: p.ID, Title: fmt.Sprintf("%s · 第%d名", title, p.Rank), Body: fmt.Sprintf("%s 当周最佳用时 %d 毫秒，请查收排名奖励。", week, p.MS), Attachments: []store.MailAttachment{{Gold: gold[p.Rank-1]}}}
	})
	if err != nil {
		r.log.Error("speed settlement", "event", event, "err", err)
		return
	}
	r.notifyMails(sent)
}
