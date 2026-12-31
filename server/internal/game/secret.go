package game

import (
	"encoding/json"
	"fmt"
	"os"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

type SecretConfig struct {
	Drop                           int `yaml:"dropPercent"`
	Seconds, Mob, Count, Gold, Exp int
	Tiers                          []secretTier
}

type secretTier struct {
	Name   string `json:"name"`
	HP     int    `json:"hp"`
	Attack int    `json:"attack"`
	Loot   int    `json:"loot"`
	Gems   int    `json:"gems"`
}

func (c *Content) loadSecret(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	s := &c.Secret
	if err := readYAML(path, s); err != nil {
		return err
	}
	if s.Drop < 1 || s.Drop > 100 || s.Seconds < 10 || s.Seconds > 1800 || s.Count < 1 || s.Count > 12 || !monsterFights(c.Monsters[s.Mob]) || c.Items[tplBless].Name == "" || min(s.Gold, s.Exp) < 1 || max(s.Gold, s.Exp) > 1000000 || len(s.Tiers) != 3 {
		return fmt.Errorf("realm.yaml: invalid run settings")
	}
	var prev secretTier
	for _, t := range s.Tiers {
		if t.Name == "" || t.HP <= prev.HP || t.Attack < prev.Attack || t.Loot <= prev.Loot || max(t.HP, t.Attack, t.Loot) > 1000 || t.Gems < 1 || t.Gems > 10 {
			return fmt.Errorf("realm.yaml: invalid affix %v", t)
		}
		prev = t
	}
	return nil
}

func (t secretTier) scale(m MonsterTpl) MonsterTpl {
	m.HP = m.HP * (100 + t.HP) / 100
	m.Atk = m.Atk * (100 + t.Attack) / 100
	m.DamageMin = m.DamageMin * (100 + t.Attack) / 100
	m.DamageMax = m.DamageMax * (100 + t.Attack) / 100
	return m
}

func (t secretTier) reward(base int) int { return base * (100 + t.Loot) / 100 }

type secretRun struct {
	affix             proto.Affix
	cfg               SecretConfig
	tier              secretTier
	level, left, last int
	end               time.Time
}

func (e *Entity) secretWeek(now time.Time) {
	if week := hallMonday(now).Format(time.DateOnly); week != e.secret.Week {
		// Preserve a pre-G86 clear before the weekly record expires.
		e.ach.SecretWon = e.ach.SecretWon || e.secret.Best > 0
		e.secret.Week, e.secret.Best = week, 0
	}
}

func (w *World) dropSecretKey(e *Entity) {
	if w.instance || e.Dead || w.content.Secret.Drop == 0 || w.rollIntn(100) >= w.content.Secret.Drop {
		return
	}
	e.secret.Keys++
	e.dirty = true
	w.sendSecret(e, 0, "获得秘境钥匙 × 1", time.Now())
}

func (w *World) sendSecret(e *Entity, seq uint32, msg string, now time.Time) {
	e.secretWeek(now)
	c := w.content.Secret
	affix := w.content.weeklyAffix(now)
	level, left, seconds := 0, 0, c.Seconds
	if r := w.secret; r != nil {
		affix, c, level, left = r.affix, r.cfg, r.level, r.left
		seconds = max(0, int((r.end.Sub(now)+time.Second-1)/time.Second))
		r.last = seconds
	}
	w.send(e, proto.CmdS2CSecret, seq, map[string]any{"affix": affix, "keys": e.secret.Keys, "best": e.secret.Best, "tiers": c.Tiers, "gold": c.Gold, "exp": c.Exp, "tier": level, "left": left, "seconds": seconds, "count": c.Count, "msg": msg})
}

func (w *World) startSecret(e *Entity, now time.Time) {
	r := w.secret
	r.end = now.Add(time.Duration(r.cfg.Seconds) * time.Second)
	for i := 0; i < r.cfg.Count; i++ {
		x, y := 18+i%4, 10+i/4
		if !w.IsWalkable(x, y) {
			x, y, _ = w.openTileIn(dsArena)
		}
		if w.spawnMonster(r.cfg.Mob, x, y, -1, 2) != nil {
			r.left++
		}
	}
	w.sendSecret(e, 0, "", now)
}

func secretTick(w *World, now time.Time) {
	r := w.secret
	for _, id := range w.bySession {
		e := w.entities[id]
		if !now.Before(r.end) {
			if r.left > 0 {
				w.sendSecret(e, 0, "秘境超时", now)
			}
			w.returnHome(e)
		} else if r.end.Sub(now) <= time.Duration(r.last-1)*time.Second {
			w.sendSecret(e, 0, "", now)
		}
		return
	}
}

func (w *World) secretKill(e *Entity, now time.Time) {
	r := w.secret
	if r == nil || e == nil || e.Kind != "player" || e.Dead || r.left == 0 || !now.Before(r.end) {
		return
	}
	r.left--
	if r.left > 0 {
		w.sendSecret(e, 0, "", now)
		return
	}
	e.secretWeek(now)
	w.recordRealmSeason(e.AccountID, r.level, now)
	e.ach.SecretWon = true
	e.secret.Best = max(e.secret.Best, r.level)
	gold, exp := affixRewards(r.tier.reward(r.cfg.Gold), r.tier.reward(r.cfg.Exp), r.affix)
	gems := make([]int, r.tier.Gems)
	for i := range gems {
		gems[i] = tplBless
	}
	w.rewardNamed(e, exp, gold, gems, "秘境")
	w.savePlayer(e)
	r.end = now.Add(8 * time.Second)
	w.sendSecret(e, 0, fmt.Sprintf("秘境通关 · 金币 +%d · 经验 +%d · 祝福宝石 × %d", gold, exp, len(gems)), now)
}

func (w *World) onSecret(sess *net.Session, f proto.Frame) {
	var req struct {
		Action string
		Tier   int
	}
	if json.Unmarshal(f.Payload, &req) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(sess)
		if e == nil || w.content == nil {
			return
		}
		msg := ""
		switch req.Action {
		case "season":
			w.send(e, proto.CmdS2CSecret, f.Seq, map[string]any{"season": w.realmSeasonBoard(e.AccountID, time.Now())})
			return
		case "enter":
			msg = w.enterSecret(e, req.Tier)
			if msg == "" {
				return
			}
		case "leave":
			if w.secret != nil && w.returnHome(e) {
				return
			}
		case "info":
			if len(w.content.Secret.Tiers) == 0 {
				msg = "秘境暂未开放"
			}
		default:
			msg = msgBadPayload
		}
		w.sendSecret(e, f.Seq, msg, time.Now())
	})
}

func (w *World) enterSecret(e *Entity, level int) string {
	c := w.content.Secret
	if level < 1 || level > len(c.Tiers) {
		return "无效秘境层级"
	}
	if w.instance || e.Dead || w.trades[e.ID] != nil {
		return "请先复活、结束交易或退出副本"
	}
	if e.secret.Keys < 1 {
		return "秘境钥匙不足"
	}
	if w.realm == nil || !w.realm.npcUpdateMu.TryLock() {
		return "秘境繁忙，请重试"
	}
	a, err := w.realm.createInstanceLocked(kindDevilSquare, func(a *World) {
		a.secret = &secretRun{cfg: c, affix: w.content.weeklyAffix(time.Now()), level: level, tier: c.Tiers[level-1]}
		a.OnTick = secretTick
	})
	w.realm.npcUpdateMu.Unlock()
	if err != nil {
		return "秘境不可用"
	}
	next := *e
	next.secret.Keys--
	if err := w.persistBag(&next); err != nil {
		w.realm.DestroyInstance(a)
		return "保存失败，请重试"
	}
	*e = next
	if !w.transfer(e, a, 20, 7) {
		w.realm.DestroyInstance(a)
	}
	return ""
}
