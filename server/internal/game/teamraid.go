package game

import (
	"fmt"
	"mirserver/internal/proto"
	"mirserver/internal/store"
	"os"
	"time"
)

type TeamRaidConfig struct {
	Mob, Seconds, Gold, Item int
	Forms                    []struct {
		Name       string
		HP, Attack int
	}
}

func (c *Content) loadTeamRaid(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	r := &c.TeamRaid
	if err := readYAML(path, r); err != nil {
		return err
	}
	m := c.Monsters[r.Mob]
	if !monsterFights(m) || !m.Boss || r.Seconds < 1 || r.Seconds > 3600 || r.Gold < 1 || c.Items[r.Item].Name == "" || len(r.Forms) != 3 {
		return fmt.Errorf("teamraid.yaml: invalid settings")
	}
	for _, f := range r.Forms {
		if f.Name == "" || min(f.HP, f.Attack) < 0 || max(f.HP, f.Attack) > 1000 {
			return fmt.Errorf("teamraid.yaml: invalid form")
		}
	}
	return nil
}
func (r TeamRaidConfig) dungeon() DungeonConfig {
	c := DungeonConfig{Seconds: r.Seconds, HPMember: 55, HPLevel: 4, AttackMember: 5, AttackLevel: 1}
	for range r.Forms {
		c.Waves = append(c.Waves, struct{ Mob, Count int }{r.Mob, 1})
	}
	return c
}

type raidDB interface {
	RaidLocked(int64, string) (bool, error)
	RaidLoot(string, string, store.MailDraft) (int64, error)
}

func (w *World) raidGate(id int64, now time.Time) string {
	db, ok := w.mailStore().(raidDB)
	if !ok {
		return "团队副本暂未开放"
	}
	locked, err := db.RaidLocked(id, hallMonday(now).Format(time.DateOnly))
	if err != nil {
		return "无法查询周进度"
	}
	if locked {
		return "本周已通关，周一重置"
	}
	return ""
}

// raidBossClear is called only by endDungeon after the server has resolved all
// waves and the loot council. Client dungeon frames never mutate this state.
func (w *World) raidLockoutState(e *Entity, now time.Time) []proto.RaidLockout {
	if e == nil {
		return nil
	}
	db, ok := w.mailStore().(interface {
		RaidBossLockouts(int64, string, string) ([]store.RaidBossLockout, error)
	})
	if !ok {
		return nil
	}
	rows, err := db.RaidBossLockouts(e.AccountID, "teamraid", hallMonday(now).Format(time.DateOnly))
	if err != nil {
		return nil
	}
	out := make([]proto.RaidLockout, 0, len(rows))
	for _, row := range rows {
		remaining := int(time.Until(time.Unix(row.ClearedAt, 0).Add(7 * 24 * time.Hour)).Seconds())
		if remaining < 0 {
			remaining = 0
		}
		out = append(out, proto.RaidLockout{Boss: row.Boss, Remaining: remaining})
	}
	return out
}

func (w *World) raidBossClear(e *Entity, boss string, now time.Time) bool {
	if e == nil || boss == "" {
		return false
	}
	db, ok := w.mailStore().(interface {
		RaidBossLocked(int64, string, string, string) (bool, error)
		ClearRaidBoss(int64, string, string, string, int64) error
	})
	if !ok {
		return false
	}
	week := hallMonday(now).Format(time.DateOnly)
	locked, err := db.RaidBossLocked(e.AccountID, "teamraid", boss, week)
	if err != nil || locked {
		return false
	}
	if err := db.ClearRaidBoss(e.AccountID, "teamraid", boss, week, now.Unix()); err != nil {
		return false
	}
	// Reuse the existing dungeon achievement metric, but only after the
	// server-confirmed raid clear (never from a client event).
	e.ach.Clears++
	return true
}
func (w *World) raidReward(e *Entity, now time.Time) string {
	r := w.dungeon.raid
	db, ok := w.mailStore().(raidDB)
	if !ok {
		return "邮件服务不可用"
	}
	m := store.MailDraft{AccountID: e.AccountID, Sender: "团队副本", Title: "王冠战利品", Body: "三阶段挑战成功，请领取本周奖励。", Attachments: []store.MailAttachment{{Gold: r.Gold}, {TplID: r.Item, Count: 1}}}
	// Bundle the bonus into the same atomic weekly mail and season write.
	if c := w.dungeon.council; c != nil && c.winner == e.AccountID {
		m.Attachments[1].Count++
		m.Body += " 含议会掷点胜出的额外一件。"
	}
	month := ""
	if len(w.content.RaidSeason) > 0 {
		month = raceMonth(now)
	}
	id, err := db.RaidLoot(hallMonday(now).Format(time.DateOnly), month, m)
	if err != nil {
		return "结算失败，未扣次数，请重试"
	}
	if id == 0 {
		return "本周已领取"
	}
	w.send(e, proto.CmdS2CMailNotify, 0, proto.MailNotify{ID: id, Title: m.Title, Msg: "团队副本奖励已寄达"})
	return "团队通关 · 本周战利品已寄至邮箱"
}
