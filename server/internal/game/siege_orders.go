package game

import "time"

var castleRates = map[string]int{"tax0": 0, "tax5": 5, "tax10": 10}

func (a *guildWar) taxOrder(w *World, e *Entity, seq uint32, rate int) {
	id, account, gid, day := e.ID, e.AccountID, e.warGuild, a.view.Load().Lord.Day
	a.world.post(func(arena *World) {
		msg := "仅在封榜前由城主盟主调税"
		if gid != 0 && gid == a.lord.ID && day == a.lord.Day && time.Now().Before(a.start) {
			if err := a.db.SetCastleTax(a.lord, account, rate); err == nil {
				a.lord.Rate = rate
				a.publish()
				msg = "城税已调整"
			}
		}
		w.post(func(dst *World) {
			if dst.entities[id] == e {
				dst.sendWar(e, seq, msg)
			}
		})
	})
}

func (a *guildWar) hired(gid int64) bool {
	for _, f := range a.flags {
		if f.MercTime > 0 && f.MercGuild == gid {
			return true
		}
	}
	return false
}
func (a *guildWar) wallOrder(e *Entity, kind string) string {
	i := a.target(e)
	if i < 0 {
		return "请靠近城门 8 格内"
	}
	f := &a.flags[i]
	if f.HP <= 0 {
		return "破门后请进圈占领"
	}
	if kind == "merc" {
		if f.MercTime > 0 || a.hired(e.warGuild) {
			return "该门或本盟已有佣兵"
		}
		if a.merit[e.AccountID]-a.spent[e.AccountID] < 10 {
			return "可用战功不足"
		}
		a.spent[e.AccountID] += 10
		f.MercGuild = e.warGuild
		f.MercTime = 10
		return "佣兵已到位"
	}
	if f.Owner != e.warGuild || f.HP >= f.MaxHP || f.Repair > 0 || f.Contested {
		return "仅可抢修无争夺的己方受损城门"
	}
	a.workers[i] = e.AccountID
	f.Repair = 6
	return "开始抢修，请留在门旁"
}

// After simultaneous volleys, before circle pressure. No resurrection on breach.
func (a *guildWar) wallTick(i int, players []*Entity, circle int64) int {
	pressure := 10
	f := &a.flags[i]
	if f.MercTime > 0 {
		if f.Owner == f.MercGuild && f.HP > 0 && circle != 0 && circle != f.Owner {
			pressure -= 8
		}
		f.MercTime--
		if f.MercTime == 0 || f.HP == 0 {
			f.MercGuild = 0
			f.MercTime = 0
		}
	}
	if f.Repair == 0 {
		return pressure
	}
	working := false
	for _, e := range players {
		if e.AccountID == a.workers[i] && !e.Dead && e.warGuild == f.Owner && a.target(e) == i {
			working = true
			break
		}
	}
	if !working || f.Contested || (circle != 0 && circle != f.Owner) || f.HP == 0 || f.HP == f.MaxHP {
		f.Repair = 0
		return pressure
	}
	f.Repair--
	switch f.Repair {
	case 3:
		f.HP = min(f.MaxHP, f.HP+15)
	case 0:
		f.HP = min(f.MaxHP, f.HP+35)
	}
	if f.HP == f.MaxHP {
		f.Repair = 0
	}
	return pressure
}
