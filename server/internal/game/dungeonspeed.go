package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func validSpeedGold(g []int) bool {
	return len(g) == 3 && g[0] <= 1000000 && g[0] >= g[1] && g[1] >= g[2] && g[2] > 0
}

func (c *Content) loadDungeonSpeed(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var a struct{ Gold []int }
	if err := readYAML(path, &a); err != nil {
		return err
	}
	if !validSpeedGold(a.Gold) || c.Dungeon.Seconds == 0 {
		return fmt.Errorf("dungeonspeed.yaml: expected party dungeon and three descending gold awards 1..1000000")
	}
	c.DungeonSpeed = a.Gold
	return nil
}

// Called only on the successful final wave. The deadline is set immediately
// before wave one; disconnects retain a seat but voluntary exits remove it.
func (w *World) recordDungeonSpeed(now time.Time) {
	d := w.dungeon
	db, ok := w.players.(*store.SQLiteStore)
	if !ok || d.raid != nil || d.isCouple() || w.content == nil || len(w.content.DungeonSpeed) == 0 {
		return
	}
	start := d.ends.Add(-time.Duration(d.cfg.Seconds) * time.Second)
	if now.Before(start) || !now.Before(d.ends) {
		return
	}
	ids := make([]int64, 0, len(d.seats))
	for id := range d.seats {
		ids = append(ids, id)
	}
	if err := db.RecordRush(store.DungeonSpeed, dailyDate(hallMonday(now)), max(int64(1), now.Sub(start).Milliseconds()), ids...); err != nil {
		w.log.Error("record dungeon speed", "err", err)
	}
}

func (w *World) dungeonSpeedBoard(id int64, now time.Time) map[string]any {
	db, ok := w.players.(*store.SQLiteStore)
	if !ok || w.content == nil || len(w.content.DungeonSpeed) == 0 {
		return map[string]any{"msg": "副本竞速暂未开放"}
	}
	return speedBoard(db, store.DungeonSpeed, w.content.DungeonSpeed, id, now)
}

func (w *World) onDungeonSpeed(s *net.Session, f proto.Frame) {
	w.post(func(w *World) {
		if e := w.playerOf(s); e != nil {
			w.send(e, proto.CmdS2CDungeonSpeed, f.Seq, w.dungeonSpeedBoard(e.AccountID, time.Now()))
		}
	})
}

func (r *Realm) settleDungeonSpeed(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if ok && c != nil && len(c.DungeonSpeed) > 0 {
		r.settleSpeed(db, store.DungeonSpeed, "副本竞速", c.DungeonSpeed, now)
	}
}
