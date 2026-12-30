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

type raidTier struct {
	Damage int `json:"damage"`
	Gold   int `json:"gold"`
}
type worldRaidConfig struct {
	HP    int `yaml:"hp"`
	Limit int
	Tiers []raidTier
}

func (c *Content) loadWorldRaid(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var a worldRaidConfig
	if err := readYAML(path, &a); err != nil {
		return err
	}
	if a.HP < 1 || a.HP > 99999999 || a.Limit < 1 || a.Limit > 99 || len(a.Tiers) < 1 || len(a.Tiers) > 4 {
		return fmt.Errorf("worldraid.yaml: expected hp 1..99999999, limit 1..99 and 1..4 tiers")
	}
	var prev raidTier
	for _, t := range a.Tiers {
		if t.Damage <= prev.Damage || t.Damage > min(a.HP, a.Limit*500) || t.Gold <= prev.Gold || t.Gold > 999999 {
			return fmt.Errorf("worldraid.yaml: require increasing reachable damage and increasing gold up to 999999")
		}
		prev = t
	}
	c.WorldRaid = a
	return nil
}

type raidRequest struct {
	Action, Week string
	Used         int
}

func (a worldRaidConfig) play(db *store.SQLiteStore, e *Entity, q raidRequest, now time.Time) (map[string]any, []store.Mail) {
	week := hallMonday(now).Format(time.DateOnly)
	msg := ""
	power := 100 + min(400, max(0, e.Atk, e.Matk))
	p, sent, err := db.WorldRaid(week, e.AccountID, func(p *store.WorldRaidProgress) []store.MailDraft {
		switch {
		case q.Action == "info":
		case q.Action != "strike" || e.AccountID <= 0:
			msg = msgBadPayload
		case e.Dead:
			msg = "请先复活"
		case q.Week != week || q.Used != p.Used:
			msg = "进度已更新，请重新出击"
		case p.Total >= a.HP:
			msg = "本周首领已被击败"
		case p.Used >= a.Limit:
			msg = "本周次数已用完"
		default:
			hit := min(power, a.HP-p.Total)
			p.Used++
			p.Total += hit
			p.Damage += hit
			msg = fmt.Sprintf("本次贡献 +%d", hit)
			var awards []store.MailDraft
			for p.Tier < len(a.Tiers) && p.Damage >= a.Tiers[p.Tier].Damage {
				t := a.Tiers[p.Tier]
				p.Tier++
				awards = append(awards, store.MailDraft{AccountID: e.AccountID, Title: fmt.Sprintf("世界团本 · 第%d档", p.Tier), Body: week + " 周贡献达标，请查收奖励。", Attachments: []store.MailAttachment{{Gold: t.Gold}}})
			}
			if len(awards) > 0 {
				msg += " · 奖励已寄送"
			}
			return awards
		}
		return nil
	})
	if err != nil {
		return map[string]any{"msg": "团本数据暂不可用，请刷新"}, nil
	}
	return map[string]any{"week": week, "hp": max(0, a.HP-p.Total), "max_hp": a.HP, "limit": a.Limit, "used": p.Used, "power": power, "damage": p.Damage, "tier": p.Tier, "tiers": a.Tiers, "msg": msg}, sent
}

func (w *World) onWorldRaid(s *net.Session, f proto.Frame) {
	var q raidRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil {
			return
		}
		state := map[string]any{"msg": "世界团本暂未开放"}
		if db, ok := w.players.(*store.SQLiteStore); ok && w.realm != nil && w.content != nil && w.content.WorldRaid.HP > 0 {
			var sent []store.Mail
			state, sent = w.content.WorldRaid.play(db, e, q, time.Now())
			w.realm.notifyMails(sent)
		}
		w.send(e, proto.CmdS2CWorldRaid, f.Seq, state)
	})
}
