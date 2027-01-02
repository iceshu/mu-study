package game

import "time"

// Private to Loren; never attach mutable engine or merit maps to a published view.
type siegeBattle struct {
	spent   map[int64]int
	workers [3]int64
	engines map[int64]*siegeEngine
	merit   map[int64]int
	hero    map[int64]string
	mvp     int64
}
type siegeEngine struct {
	Kind    string `json:"kind"`
	Gate    int    `json:"gate"`
	Build   int    `json:"build"`
	Shots   int    `json:"shots"`
	Builder int64  `json:"-"`
}
type siegeReport struct {
	Credit int          `json:"credit"`
	Hired  bool         `json:"hired"`
	Engine *siegeEngine `json:"engine,omitempty"`
	Target int          `json:"target"`
	Wave   int64        `json:"wave"`
	Rally  int          `json:"rally"`
	Merit  int          `json:"merit"`
	Leader string       `json:"leader"`
	Best   int          `json:"best"`
	Gold   int          `json:"gold"`
}

func (a *guildWar) resetSiege() {
	a.siegeBattle = siegeBattle{}
	if a.cfg.Slots == 0 {
		return
	}
	a.spent = make(map[int64]int)
	a.engines = make(map[int64]*siegeEngine)
	a.merit = make(map[int64]int)
	a.hero = make(map[int64]string)
	for _, i := range []int{0, 2} {
		a.flags[i].HP = 100
		a.flags[i].MaxHP = 100
	}
}
func (a *guildWar) mvpGold() int { return max(1, a.cfg.Tax/10) }
func (a *guildWar) award(id int64, n int) {
	if id <= 0 || a.merit == nil || n <= 0 {
		return
	}
	a.merit[id] += n
	if a.merit[id] > a.merit[a.mvp] || (a.merit[id] == a.merit[a.mvp] && id < a.mvp) {
		a.mvp = id
	}
}
func (a *guildWar) earn(e *Entity, n int) {
	if a.hero != nil {
		a.hero[e.AccountID] = e.Name
		a.award(e.AccountID, n)
	}
}
func (a *guildWar) captureMerit(players []*Entity, f *warFlag, id int64) {
	for _, p := range players {
		dx, dy := p.X-f.X, p.Y-f.Y
		if !p.Dead && p.warGuild == id && dx*dx+dy*dy <= a.cfg.Radius*a.cfg.Radius {
			a.earn(p, 20)
		}
	}
}
func (a *guildWar) target(e *Entity) int {
	for _, i := range []int{0, 2} {
		f := a.flags[i]
		dx, dy := e.X-f.X, e.Y-f.Y
		if dx*dx+dy*dy <= 64 {
			return i
		}
	}
	return -1
}
func (a *guildWar) build(e *Entity, kind string, now time.Time) string {
	if a.cfg.Slots == 0 || !a.running || !a.active(now) || e.Dead || e.warGuild == 0 || !a.view.Load().qualified(e.warGuild) {
		return "仅限存活的参战成员"
	}
	if kind == "merc" || kind == "repair" {
		return a.wallOrder(e, kind)
	}
	if kind != "ballista" && kind != "catapult" {
		return "未知器械"
	}
	if a.engines[e.warGuild] != nil {
		return "战盟器械使用中"
	}
	i := a.target(e)
	if i < 0 {
		return "请靠近城门 8 格内"
	}
	f := a.flags[i]
	if f.Owner == e.warGuild && kind != "ballista" {
		return "己方城门只能架设守城弩"
	}
	if f.Owner != e.warGuild && f.HP == 0 {
		return "城门已破，请进圈占领"
	}
	engine := &siegeEngine{Kind: kind, Gate: i, Build: 3, Shots: 5, Builder: e.AccountID}
	if kind == "ballista" {
		engine.Build = 1
	}
	a.engines[e.warGuild] = engine
	a.hero[e.AccountID] = e.Name
	return "开始建造"
}

// Resolve volleys simultaneously. A breach cannot be repaired until recapture.
func (a *guildWar) fireEngines() {
	var delta [3]int
	for guild, m := range a.engines {
		if m.Build > 0 {
			m.Build--
			continue
		}
		f := a.flags[m.Gate]
		if f.HP > 0 {
			if f.Owner != guild {
				damage := 10
				if m.Kind == "catapult" {
					damage = 20
				}
				delta[m.Gate] -= damage
				a.award(m.Builder, 2)
			} else if m.Kind == "ballista" {
				delta[m.Gate] += 15
			}
		}
		m.Shots--
		if m.Shots == 0 {
			delete(a.engines, guild)
		}
	}
	for _, i := range []int{0, 2} {
		f := &a.flags[i]
		if f.MercTime > 0 && f.HP > 0 && f.MercGuild != f.Owner {
			delta[i] -= 8
		}
		f.HP = max(0, min(f.MaxHP, f.HP+delta[i]))
	}
}

// Re-evaluate at the wave boundary: no forward spawn through a lost or damaged gate.
func (a *guildWar) rally(id int64) int {
	if id != 0 && a.cfg.Slots > 0 {
		for _, i := range []int{0, 2} {
			f := a.flags[i]
			if f.Owner == id && f.HP > 50 && !f.Contested {
				return i
			}
		}
	}
	return -1
}
func (a *guildWar) respawn(id int64) (int, int) {
	if i := a.rally(id); i >= 0 {
		return a.flags[i].X, a.flags[i].Y
	}
	return warSpawn(id)
}
func (a *guildWar) report(e *Entity, now time.Time) *siegeReport {
	r := &siegeReport{Target: a.target(e), Rally: a.rally(e.warGuild), Wave: a.nextWave(now).Unix() - now.Unix(), Merit: a.merit[e.AccountID], Leader: a.hero[a.mvp], Best: a.merit[a.mvp], Gold: a.mvpGold()}
	r.Credit = r.Merit - a.spent[e.AccountID]
	r.Hired = a.hired(e.warGuild)
	if m := a.engines[e.warGuild]; m != nil {
		copy := *m
		r.Engine = &copy
	}
	return r
}
