package game

import (
	"encoding/json"
	"fmt"
	"os"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

type TrialConfig struct {
	Mob, Count, Gold, Exp int
	HP                    int `yaml:"hpStep"`
	Attack                int `yaml:"attackStep"`
	Break                 int `yaml:"breakSec"`
	Cap                   int `yaml:"rewardCap"`
}

func (c *Content) loadTrial(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	t := &c.Trial
	if err := readYAML(path, t); err != nil {
		return err
	}
	m := c.Monsters[t.Mob]
	if !monsterFights(m) || m.HP <= 0 || m.Boss || t.Count < 1 || t.Count > 12 ||
		t.Break < 1 || t.Break > 30 || t.HP < 1 || t.HP > 1000 || t.Attack < 1 || t.Attack > 1000 ||
		t.Cap < 1 || t.Cap > 1000 || t.Gold < 1 || t.Gold > 100000 || t.Exp < 1 || t.Exp > 100000 {
		return fmt.Errorf("trial.yaml: invalid monster, pacing, scaling or rewards")
	}
	return nil
}

func (c TrialConfig) reward(wave int) (gold, exp int) {
	mult := min(max(1, wave), c.Cap)
	return c.Gold * mult, c.Exp * mult
}

type trialRun struct {
	cfg      TrialConfig
	player   int64
	wave     int
	alive    map[int64]bool
	next     time.Time
	paidGold int
}

func (r *trialRun) scale(m MonsterTpl) MonsterTpl {
	n := r.wave - 1
	m.HP = m.HP * (100 + n*r.cfg.HP) / 100
	attack := 100 + n*r.cfg.Attack
	m.Atk = m.Atk * attack / 100
	m.DamageMin = m.DamageMin * attack / 100
	m.DamageMax = m.DamageMax * attack / 100
	return m
}

func (w *World) sendTrial(e *Entity, seq uint32, msg string) {
	c := w.content.Trial
	s := proto.TrialState{Best: e.trialBest, Msg: msg}
	if r := w.trial; r != nil {
		c = r.cfg
		s.Wave, s.Remaining = r.wave, len(r.alive)
	}
	s.Count, s.BreakSec, s.RewardCap = c.Count, c.Break, c.Cap
	s.Gold, s.Exp = c.reward(s.Wave)
	if s.Wave > 0 && s.Remaining == 0 {
		s.Gold = w.trial.paidGold
	}
	w.send(e, proto.CmdS2CTrial, seq, s)
}

func (w *World) tickTrial(now time.Time) {
	r := w.trial
	e := w.entities[r.player]
	if e == nil || e.Dead || len(r.alive) > 0 || now.Before(r.next) {
		return
	}
	r.wave++
	r.alive = make(map[int64]bool, r.cfg.Count)
	for i := 0; i < r.cfg.Count; i++ {
		x, y := 18+i%4, 10+i/4
		if !w.IsWalkable(x, y) {
			x, y, _ = w.openTileIn(dsArena)
		}
		m := w.spawnMonster(r.cfg.Mob, x, y, -1, 0)
		if m == nil {
			w.returnHome(e)
			return
		}
		m.TargetID = e.ID
		r.alive[m.ID] = true
	}
	w.sendTrial(e, 0, "")
}

func trialKill(w *World, mob, _ *Entity) {
	r := w.trial
	e := w.entities[r.player]
	if e == nil || e.Dead || !r.alive[mob.ID] {
		return
	}
	delete(r.alive, mob.ID)
	if len(r.alive) == 0 {
		now := time.Now()
		r.next = now.Add(time.Duration(r.cfg.Break) * time.Second)
		w.recordTrialSeason(e.AccountID, r.wave, now)
		e.trialBest = max(e.trialBest, r.wave)
		gold, exp := r.cfg.reward(r.wave)
		if _, ok := addGold(e.Gold, gold); !ok {
			gold = 0
		}
		r.paidGold = gold
		w.rewardNamed(e, exp, gold, nil, "无尽试炼")
		w.savePlayer(e)
	}
	w.sendTrial(e, 0, "")
}

func (w *World) onTrial(sess *net.Session, f proto.Frame) {
	var req struct {
		Action string `json:"action"`
	}
	if json.Unmarshal(f.Payload, &req) != nil {
		req.Action = ""
	}
	w.post(func(w *World) {
		e := w.playerOf(sess)
		if e == nil || w.content == nil {
			return
		}
		if req.Action == "season" {
			w.send(e, proto.CmdS2CTrial, f.Seq, map[string]any{"season": w.trialSeasonBoard(e.AccountID, time.Now())})
			return
		}
		msg, moved := w.trialAction(e, req.Action)
		if !moved {
			w.sendTrial(e, f.Seq, msg)
		}
	})
}

func (w *World) trialAction(e *Entity, action string) (string, bool) {
	if action == "info" {
		return "", false
	}
	if action == "leave" && w.trial != nil {
		return "", w.returnHome(e)
	}
	if action != "enter" {
		return msgBadPayload, false
	}
	cfg := w.content.Trial
	if cfg.Count == 0 {
		return "无尽试炼暂未开放", false
	}
	if w.instance || e.Dead || w.trades[e.ID] != nil {
		return "请先复活、退出副本或结束交易", false
	}
	if w.realm == nil || !w.realm.npcUpdateMu.TryLock() {
		return "副本繁忙，请重试", false
	}
	arena, err := w.realm.createInstanceLocked(kindDevilSquare, func(a *World) {
		a.trial = &trialRun{cfg: cfg}
		a.OnKill = trialKill
	})
	w.realm.npcUpdateMu.Unlock()
	if err != nil {
		return "副本不可用", false
	}
	if !w.transfer(e, arena, 20, 7) {
		w.realm.DestroyInstance(arena)
		return "进入失败", false
	}
	return "", true
}
