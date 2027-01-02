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

const towerTop = 100 // End of authored bands and sweep ceiling, not a play limit.

type TowerConfig struct {
	Free, Fee, Wave int
	HPStep          int `yaml:"hpStep"`
	AttackStep      int `yaml:"attackStep"`
	Gold            int `yaml:"goldPerFloor"`
	Exp             int `yaml:"expPerFloor"`
	Bonus           int `yaml:"firstBonus"`
	Gem             int `yaml:"gemPercent"`
	Sweep           int `yaml:"sweepPercent"`
	Bands           []struct{ End, Mob, Boss int }
}

func (c *Content) loadTower(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	t := &c.Tower
	if err := readYAML(path, t); err != nil {
		return err
	}
	if t.Free < 0 || t.Fee <= 0 || t.Wave < 1 || t.Wave > 12 ||
		t.HPStep <= 0 || t.AttackStep <= 0 || t.Gold <= 0 || t.Exp <= 0 || t.Bonus <= 0 ||
		t.Gem < 0 || t.Gem > 100 || t.Sweep <= 0 || t.Sweep >= 100 || c.Items[tplBless].Name == "" {
		return fmt.Errorf("tower.yaml: invalid economy or wave")
	}
	last := 0
	for _, b := range t.Bands {
		m, boss := c.Monsters[b.Mob], c.Monsters[b.Boss]
		if b.End <= last || m.Boss || !boss.Boss || !monsterFights(m) || !monsterFights(boss) {
			return fmt.Errorf("tower.yaml: invalid band %+v", b)
		}
		last = b.End
	}
	if last != towerTop {
		return fmt.Errorf("tower.yaml: expected %d floors", towerTop)
	}
	return nil
}

// One private arena per visit. Never mutate shared monster templates.
type towerRun struct {
	affix            proto.Affix
	cfg              TowerConfig
	floor, remaining int
	nextWave         time.Time
	mob              int
	boss             *Entity
}

func (w *World) towerStats(m MonsterTpl) MonsterTpl {
	if r := w.trial; r != nil {
		return r.scale(m)
	}
	if w.secret != nil {
		return affixStats(w.secret.tier.scale(m), w.secret.affix)
	}
	if d := w.dungeon; d != nil {
		return affixStats(d.scale(m), d.affix)
	}
	if r := w.tower; r != nil {
		scale := 100 + (r.floor-1)*r.cfg.AttackStep
		m.HP = m.HP * (100 + (r.floor-1)*r.cfg.HPStep) / 100
		m.Atk = m.Atk * scale / 100
		m.DamageMin = m.DamageMin * scale / 100
		m.DamageMax = m.DamageMax * scale / 100
		return affixStats(affixStats(m, r.affix), towerDepth(r.floor))
	}
	return m
}

// Keep the preview and spawn selection on the same band boundaries.
func (c TowerConfig) encounter(floor int) (mob, tpl, count int) {
	for _, b := range c.Bands {
		if floor <= b.End || b.End == towerTop {
			if floor%5 == 0 {
				return b.Mob, b.Boss, 1
			}
			return b.Mob, b.Mob, c.Wave
		}
	}
	return 0, 0, 0
}

func (w *World) startFloor(e *Entity) {
	r := w.tower
	if r.remaining != 0 || e.Dead {
		return
	}
	r.floor++
	mob, tpl, count := r.cfg.encounter(r.floor)
	r.mob, r.boss = mob, nil
	for i := 0; i < count; i++ {
		x, y := 18+i%4, 10+i/4
		if !w.IsWalkable(x, y) {
			x, y, _ = w.openTileIn(dsArena)
		}
		if m := w.spawnMonster(tpl, x, y, -1, 2); m != nil {
			if r.floor%5 == 0 {
				r.boss = m
			} else if i == 0 {
				r.nextWave = time.Now().Add(20 * time.Second)
			}
			r.remaining++
		}
	}
}

func (e *Entity) towerPrice(c TowerConfig, now time.Time) (free, fee int) {
	if day := dailyDate(now); e.tower.Day != day {
		e.tower = store.TowerProgress{Day: day, Best: e.tower.Best, Spent: e.tower.Spent}
	}
	free = max(0, c.Free-e.tower.Used)
	if free == 0 {
		fee = c.Fee
	}
	return
}

func (w *World) sendTower(e *Entity, seq uint32, msg string) {
	w.sendTowerState(e, seq, msg, false)
}

func (w *World) sendTowerState(e *Entity, seq uint32, msg string, season bool) {
	c := w.content.Tower
	now := time.Now()
	free, fee := e.towerPrice(c, now)
	s := proto.TowerState{Affix: w.content.weeklyAffix(now), Best: e.tower.Best, Free: free, Fee: fee, Swept: e.tower.Swept, SweepPercent: c.Sweep, Msg: msg}
	if r := w.tower; r != nil {
		s.Affix, s.Floor, s.Remaining = r.affix, r.floor, r.remaining
	}
	s.Seals = towerBalance(e.tower)
	if w.tower == nil && len(c.Bands) > 0 {
		s.Shop = w.content.towerShop()
	}
	w.towerEncounter(&s)
	if season {
		s.Season = w.towerSeasonBoard(e.AccountID, now)
	}
	w.send(e, proto.CmdS2CTowerState, seq, s)
}

func towerKill(w *World, _ *Entity, killer *Entity) {
	r := w.tower
	if killer == nil || killer.Kind != "player" || killer.Dead || r.remaining <= 0 {
		return
	}
	r.remaining--
	if r.remaining != 0 {
		w.sendTower(killer, 0, "")
		return
	}
	f, c := r.floor, r.cfg
	w.recordTowerSeason(killer.AccountID, f, time.Now())
	r.nextWave = time.Time{}
	gold, exp := c.payout(f, killer.tower.Best, r.affix)
	msg := fmt.Sprintf("第 %d 层通关", f)
	var items []int
	if f%10 == 0 {
		if killer.tower.Best < f {
			msg += " · 首通"
		}
		if w.rollIntn(100) < c.Gem {
			items = []int{tplBless}
			msg += " · 祝福宝石"
		}
	}
	if w.dropEgg(killer, w.content.SpriteEvo.Tower) {
		msg += " · 精灵蛋"
	}
	if f > killer.tower.Best {
		msg += fmt.Sprintf(" · 塔印 +%d", towerSeals(f)-towerSeals(killer.tower.Best))
		if f%10 == 0 {
			msg += " · 已存档"
		}
	}
	killer.tower.Best = max(killer.tower.Best, f)
	w.rewardNamed(killer, exp, gold, w.rollGem(items, w.content.Gems.Tower), "万魔塔")
	w.savePlayer(killer)
	w.sendTower(killer, 0, fmt.Sprintf("%s · 金币 +%d · 经验 +%d", msg, gold, exp))
}

func (c TowerConfig) sweepYield(n int) (gold, exp int) {
	sum := n * (n + 1) / 2
	return sum * c.Gold * c.Sweep / 100, sum * c.Exp * c.Sweep / 100
}

func (w *World) stageTowerSweep(e *Entity, c TowerConfig) (string, bool) {
	if e.tower.Swept || e.tower.Best < 1 {
		return "今日已扫荡或尚未通关", false
	}
	n := min(towerTop, e.tower.Best)
	gold, exp := c.sweepYield(n)
	next := *e
	balance, ok := addGold(next.Gold, gold)
	if !ok {
		return "金币已达上限", false
	}
	next.Gold = balance
	next.ach.Earned += gold
	next.tower.Swept = true
	w.applyExp(&next, exp)
	*e = next
	return fmt.Sprintf("扫荡 %d 层 · 金币 +%d · 经验 +%d", n, gold, exp), true
}

func (w *World) sweepTower(e *Entity, c TowerConfig) string {
	next := *e
	msg, ok := w.stageTowerSweep(&next, c)
	if !ok {
		return msg
	}
	leveled := next.Level > e.Level
	if err := w.persistBag(&next); err != nil {
		return "保存失败，请重试"
	}
	*e = next
	w.sendExpGain(e, leveled)
	w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	return msg
}

func (w *World) onTower(sess *net.Session, f proto.Frame) {
	var req proto.TowerRequest
	if json.Unmarshal(f.Payload, &req) != nil {
		req.Action = ""
	}
	w.post(func(w *World) {
		e := w.playerOf(sess)
		if e == nil || w.content == nil {
			return
		}
		msg, transferred := w.towerAction(e, req)
		if !transferred {
			w.sendTowerState(e, f.Seq, msg, req.Action == "season")
		}
	})
}

// A successful map handoff replaces the reply with the destination state.
func (w *World) towerAction(e *Entity, req proto.TowerRequest) (string, bool) {
	c := w.content.Tower
	if req.Action == "leave" && w.tower != nil {
		return "", w.returnHome(e)
	}
	if len(c.Bands) == 0 {
		return "万魔塔暂未开放", false
	}
	if req.Action == "info" || req.Action == "season" {
		return "", false
	}
	if e.Dead || w.trades[e.ID] != nil {
		return "请复活或结束交易后再试", false
	}
	if w.tower != nil && req.Action == "next" {
		w.startFloor(e)
		return "", false
	}
	// Repeat a cleared visit through the normal fee, persistence and handoff path.
	repeat := req.Action == "repeat" && w.tower != nil && w.tower.remaining == 0
	if w.instance && !repeat {
		return "请先退出副本", false
	}
	if repeat {
		req.Action = "enter"
	}
	_, fee := e.towerPrice(c, time.Now())
	switch req.Action {
	case "buy":
		return w.buyTower(e, req.Tpl), false
	case "sweep":
		return w.sweepTower(e, c), false
	case "enter":
		if req.Fee != fee {
			return "入场费用已变更，请确认", false
		}
		if e.Gold < fee {
			return "金币不足", false
		}
		// Content publication may hold this lock while waiting on our world queue.
		if w.realm == nil || !w.realm.npcUpdateMu.TryLock() {
			return "副本繁忙，请重试", false
		}
		arena, err := w.realm.createInstanceLocked(kindDevilSquare, func(a *World) {
			a.tower = &towerRun{cfg: c, floor: towerEntry(e.tower.Best) - 1, affix: w.content.weeklyAffix(time.Now())}
			a.OnKill = towerKill
			a.OnTick = towerTick
			a.OnDamage = towerDamage
		})
		w.realm.npcUpdateMu.Unlock()
		if err != nil {
			return "副本不可用", false
		}
		next := *e
		next.Gold -= fee
		next.tower.Used++
		w.gainPass(&next, time.Now(), "tower", 1)
		if err := w.persistBag(&next); err != nil {
			w.realm.DestroyInstance(arena)
			return "保存失败，请重试", false
		}
		*e = next
		if !w.transfer(e, arena, 20, 7) {
			w.realm.DestroyInstance(arena)
		}
		return "", true
	}
	return msgBadPayload, false
}
