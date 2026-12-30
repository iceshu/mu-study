package game

import (
	"fmt"
	"os"
	"time"
)

type CoupleConfig struct{ Seconds, Intimacy, Guard, Count, Boss int }

func (c *Content) loadCouple(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	d := &c.Couple
	if err := readYAML(path, d); err != nil {
		return err
	}
	guard, boss := c.Monsters[d.Guard], c.Monsters[d.Boss]
	if d.Seconds < 1 || d.Seconds > 3600 || d.Intimacy < 1 || d.Intimacy > 10000 || d.Count < 1 || d.Count > 12 || !monsterFights(guard) || guard.Boss || !monsterFights(boss) || !boss.Boss {
		return fmt.Errorf("coupledungeon.yaml: invalid trial")
	}
	return nil
}
func (c CoupleConfig) dungeon() DungeonConfig {
	return DungeonConfig{Seconds: c.Seconds, Free: 1, HPMember: 35, HPLevel: 3, AttackLevel: 1, Waves: []struct{ Mob, Count int }{{c.Guard, c.Count}, {c.Boss, 1}}}
}

// Called with the social lock, never under partyBook.mu.
func (b *friendBook) coupleValid(id, k int64) bool {
	if id == k || k == 0 || b.bonds[id].Partner != k || b.bonds[k].Partner != id || b.users[id] == nil || b.users[k] == nil {
		return false
	}
	p := b.users[id].pairs[k]
	return p.Sender == mutual && p.Blocks == 0
}
func (w *World) coupleGate(id int64, now time.Time) (int64, string) {
	b := w.realm.friends
	if b == nil || b.marriage.Days == 0 || w.content.Couple.Seconds == 0 {
		return 0, "夫妻副本暂未开放"
	}
	b.Lock()
	defer b.Unlock()
	k := b.bonds[id].Partner
	if !b.coupleValid(id, k) {
		return 0, "仅限已结婚且互为好友的伴侣参加"
	}
	locked, err := b.db.CoupleLocked(id, k, hallMonday(now).Format(time.DateOnly))
	if err != nil {
		return 0, "无法查询周进度"
	}
	if locked {
		return k, "一方本周已通关，周一重置"
	}
	return k, ""
}
func (w *World) coupleReward(now time.Time) string {
	d := w.dungeon
	id, k := d.couple[0], d.couple[1]
	if !d.connected(id) || !d.connected(k) {
		return "双方需在线完成试炼，未扣次数"
	}
	b := w.realm.friends
	b.Lock()
	defer b.Unlock()
	if !b.coupleValid(id, k) {
		return "伴侣关系已变化，未扣次数"
	}
	p := b.users[id].pairs[k]
	bonus := w.content.Couple.Intimacy
	ok, err := b.db.ClearCouple(p, hallMonday(now).Format(time.DateOnly), bonus)
	if err != nil {
		return "结算失败，请重试"
	}
	if !ok {
		return "本周已领取"
	}
	p.Points += bonus
	b.users[id].pairs[k], b.users[k].pairs[id] = p, p
	for _, i := range d.couple {
		b.push(i, 0, "", "", nil)
		b.pushMarriage(i, 0, "", now.Unix())
	}
	return fmt.Sprintf("同心试炼通关 · 亲密度 +%d", bonus)
}
func (d *dungeonRun) connected(id int64) bool { v, ok := d.seats[id]; return ok && v == nil }
func (d *dungeonRun) isCouple() bool          { return d.couple[0] != 0 }
