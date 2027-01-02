package game

import (
	"fmt"
	"time"

	"mirserver/internal/proto"
)

// Alternate a faster attacker with a fast pursuer. Name the elite before AOI spawn.
func eliteName(wave int) string {
	if wave%2 == 1 {
		return "狂袭"
	}
	return "疾行"
}

func eliteHint(wave int) string {
	if wave%2 == 1 {
		return "狂袭·攻击间隔−25%"
	}
	return "疾行·移速+50%"
}

func (w *World) spawnElite(tpl, x, y, wave int) *Entity {
	m := w.spawnNamedMonster(tpl, x, y, -1, 3, "【"+eliteName(wave)+"】"+w.content.Monsters[tpl].Name)
	if m != nil {
		if wave%2 == 1 {
			m.frenzied = true
		} else {
			m.Speed *= 1.5
		}
	}
	return m
}

func (d EventDef) preview() string {
	if d.Kind == kindBloodCastle {
		return fmt.Sprintf("通关 %d 金币 · %d 经验 · 祝福宝石｜破晶加灵魂、玛雅", bcWinGold, bcWinExp)
	}
	return fmt.Sprintf("每分 %d 金币 · %d 经验｜前三名另获宝石", dsGoldPer, dsExpPerScore)
}

func (s *eventScript) encounter() proto.Encounter {
	p := proto.Encounter{Preview: s.def.preview()}
	if s.phase == "kill" || s.phase == "fight" {
		p.Wave = s.wave
		if !s.nextWave.IsZero() && s.nextWave.Before(s.ends) {
			p.NextWaveAt = s.nextWave.UnixMilli()
			p.Warning = "下波精英 " + eliteHint(s.wave+1)
		}
	}
	if s.phase == "wait" {
		p.Warning = "首波精英 " + eliteHint(1)
	}
	if s.phase != "over" && s.boss != nil && !s.boss.Dead {
		if s.def.Kind == kindBloodCastle {
			p.Warning = "50% 召唤两名护卫"
			if s.phaseTwo {
				p.Warning = "二阶段 · 护卫增援"
			}
		} else {
			p.Warning = "50% 狂暴"
			if s.phaseTwo {
				p.Warning = "狂暴·攻击间隔−25%"
			}
			if p.NextWaveAt != 0 {
				p.Warning += " / 下波" + eliteName(s.wave+1)
			}
		}
	}
	return p
}

func (s *eventScript) damage(w *World, _, target *Entity, _ int) {
	if s.phase == "over" || target != s.boss || s.phaseTwo || target.HP <= 0 || target.HP > target.MaxHP/2 {
		return
	}
	s.phaseTwo = true
	if s.def.Kind == kindBloodCastle {
		for _, dx := range []int{-1, 1} {
			x, y := target.X+dx, target.Y
			if !w.IsWalkable(x, y) {
				x, y = target.X, target.Y
			}
			w.spawnMonster(bcWaveTpls[0], x, y, -1, 3)
		}
	} else {
		target.frenzied = true
	}
	s.tell(w, s.encounter().Warning)
}

// Timed reinforcements are avoidable: clearing the pack cancels the deadline.
func towerTick(w *World, now time.Time) {
	r := w.tower
	if r.nextWave.IsZero() || now.Before(r.nextWave) || r.remaining == 0 {
		return
	}
	r.nextWave = time.Time{}
	if x, y, ok := w.openTileIn([4]int{17, 10, 22, 13}); ok && w.spawnElite(r.mob, x, y, r.floor+1) != nil {
		r.remaining++
	}
	for _, e := range w.playerEntities() {
		w.sendTower(e, 0, "")
	}
}

func towerDamage(w *World, _, target *Entity, _ int) {
	if target != w.tower.boss || target.frenzied || target.HP <= 0 || target.HP > target.MaxHP/2 {
		return
	}
	target.frenzied = true
	for _, e := range w.playerEntities() {
		w.sendTower(e, 0, "首领狂暴！攻击间隔缩短 25%")
	}
}

func (c TowerConfig) payout(f, best int, a proto.Affix) (int, int) {
	gold := c.Gold * f
	if f%10 == 0 && best < f {
		gold += c.Bonus
	}
	gold, xp := affixRewards(gold, c.Exp*f, a)
	return affixRewards(gold, xp, towerDepth(f))
}

func (w *World) towerEncounter(s *proto.TowerState) {
	s.Entry = towerEntry(s.Best)
	f, c := s.Entry, w.content.Tower
	p := &s.Encounter
	if r := w.tower; r != nil {
		f, c = r.floor, r.cfg
		switch {
		case r.remaining == 0:
			s.CanRepeat = true
			f++
		case r.boss != nil:
			p.Warning = "50% 狂暴"
			if r.boss.frenzied {
				p.Warning = "狂暴 · 攻击间隔−25%"
			}
		case !r.nextWave.IsZero():
			p.Wave, p.NextWaveAt, p.Warning = 1, r.nextWave.UnixMilli(), eliteHint(f+1)
		default:
			p.Wave, p.Warning = 2, eliteHint(f+1)
		}
	}
	_, tpl, count := c.encounter(f)
	if count > 0 {
		s.PreviewEnemy = fmt.Sprintf("%s ×%d", w.content.Monsters[tpl].Name, count)
	}
	s.GemPercent = c.Gem
	s.Depth = towerDepth(f)
	if len(c.Bands) > 0 {
		s.Milestone = (s.Best/10 + 1) * 10
		first, _ := c.payout(s.Milestone, s.Best, s.Affix)
		replay, _ := c.payout(s.Milestone, s.Milestone, s.Affix)
		s.MilestoneGold = first - replay
	}
	if w.tower == nil && !s.Swept && s.Best > 0 {
		s.SweepGold, s.SweepExp = c.sweepYield(min(towerTop, s.Best))
	}
	gold, xp := c.payout(f, s.Best, s.Affix)
	s.PreviewGold, s.PreviewExp = gold, xp
	p.Preview = fmt.Sprintf("%d 层 · %d 金币 · %d 经验", f, gold, xp)
	if f%10 == 0 {
		p.Preview += fmt.Sprintf(" · 祝福 %d%%", c.Gem)
	}
}
