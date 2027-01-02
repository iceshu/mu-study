package game

import (
	"encoding/json"
	"mirserver/internal/proto"
	"mirserver/internal/store"
	"time"
)

const trioDaily = 5

type trioTier struct {
	Name string `json:"name"`
	At   int    `json:"at"`
	Gold int    `json:"gold"`
}

var trioTiers = []trioTier{{"青铜", 10, 5000}, {"白银", 60, 15000}, {"黄金", 180, 35000}, {"钻石", 400, 80000}}

func trioReward(peak int) (string, int) {
	for i := len(trioTiers) - 1; i >= 0; i-- {
		t := trioTiers[i]
		if peak >= t.At {
			return t.Name, t.Gold
		}
	}
	return "", 0
}

type trioUnit struct {
	Name  string `json:"name"`
	Class int    `json:"class"`
	Power int    `json:"power"`
}
type trioDraft struct {
	Captain trioUnit    `json:"captain"`
	Allies  [4]trioUnit `json:"allies"`
	Enemies [4]trioUnit `json:"enemies"`
	Block   int         `json:"block"`
}
type trioBattle struct {
	Units  [6]trioUnit `json:"units"`
	Frames [][6]int    `json:"frames"`
	Win    bool        `json:"win"`
	Delta  int         `json:"delta"`
}
type trioState struct {
	store.TrioRecord
	Month  string      `json:"month"`
	Daily  int         `json:"daily"`
	Tiers  []trioTier  `json:"tiers"`
	Offer  *trioDraft  `json:"offer,omitempty"`
	Battle *trioBattle `json:"battle,omitempty"`
	Msg    string      `json:"msg,omitempty"`
}

// Deal distinct nearby mirrors without replacement. Fill thin realms with
// mercenaries scaled to the captain, not duplicate copies of a real character.
func (w *World) dealTrio(db *store.SQLiteStore, e *Entity) (*trioDraft, error) {
	_, rows, err := db.ArenaWindow(e.AccountID, 10)
	if err != nil {
		return nil, err
	}
	d := &trioDraft{Captain: trioUnit{e.Name, e.Class, max(1, w.combatPower(e))}, Block: w.rollIntn(4)}
	pool := []trioUnit{}
	for _, a := range rows {
		p := a.Defense
		if a.ID != e.AccountID && p.Power > 0 {
			pool = append(pool, trioUnit{p.Name, p.Class, p.Power})
		}
	}
	names := []string{"流火", "青岚", "霜月", "破军", "寒星", "赤羽", "暮刃", "夜歌"}
	for i := len(pool); i < 8; i++ {
		pool = append(pool, trioUnit{"佣兵·" + names[i], 1 + i%3, max(1, d.Captain.Power*(90+w.rollIntn(21))/100)})
	}
	for i := 0; i < 8; i++ {
		j := i + w.rollIntn(len(pool)-i)
		pool[i], pool[j] = pool[j], pool[i]
	}
	copy(d.Allies[:], pool[:4])
	copy(d.Enemies[:], pool[4:])
	return d, nil
}

func (w *World) trioAction(db *store.SQLiteStore, e *Entity, q proto.ArenaRequest, now time.Time) trioState {
	month, day := ladderSeason(now), dailyDate(now)
	s := trioState{Month: month, Daily: trioDaily, Tiers: trioTiers}
	fail := func(msg string) trioState { s.Msg = msg; return s }
	p, err := db.Trio(month, e.AccountID)
	if err != nil {
		return fail("战队数据暂不可用")
	}
	if p.Day != day {
		p.Day, p.Used, p.Draft = day, 0, ""
	}
	s.TrioRecord = p
	if p.Used >= trioDaily {
		return fail("今日已完赛，明日零点再战")
	}
	if p.Draft != "" {
		if json.Unmarshal([]byte(p.Draft), &s.Offer) != nil {
			return fail("阵容读取失败")
		}
	}
	if q.Action == "trio" {
		if s.Offer != nil {
			return s
		}
		d, err := w.dealTrio(db, e)
		if err != nil {
			return fail("请先登记竞技场镜像")
		}
		data, err := json.Marshal(d)
		if err != nil {
			return fail("阵容生成失败")
		}
		p.Draft = string(data)
		if db.SaveTrio(month, e.AccountID, p) != nil {
			return fail("请重新匹配")
		}
		s.Revision++
		s.Offer = d
		return s
	}
	if s.Offer == nil || q.Month != month || q.Revision != p.Revision {
		return fail("阵容已更新，请重新确认")
	}
	if w.instance || e.Dead || w.trades[e.ID] != nil {
		return fail("请先复活、退出副本或结束交易")
	}
	b := s.Offer.fight(q)
	if b == nil {
		return fail("请检查禁选、队员与集火目标")
	}
	b.Delta = -min(p.Points, 4)
	if b.Win {
		b.Delta = 10
	}
	p.Points += b.Delta
	p.Peak = max(p.Peak, p.Points)
	p.Used++
	p.Draft = ""
	if db.SaveTrio(month, e.AccountID, p) != nil {
		return fail("结算失败，请重新匹配")
	}
	p.Revision++
	s.TrioRecord = p
	s.Offer = nil
	s.Battle = b
	return s
}

// Simultaneous volleys: guards absorb 1/4, mages splash, archers burst
// every third turn. Both sides retarget the weakest survivor after a kill.
func (d trioDraft) fight(q proto.ArenaRequest) *trioBattle {
	if q.Ban < 1 || q.Ban > 4 || q.Focus < 1 || q.Focus > 4 || q.Focus == q.Ban || len(q.Picks) != 2 || q.Picks[0] == q.Picks[1] {
		return nil
	}
	b := &trioBattle{}
	b.Units[0] = d.Captain
	for i, n := range q.Picks {
		if n < 1 || n > 4 || n == d.Block+1 {
			return nil
		}
		b.Units[i+1] = d.Allies[n-1]
	}
	focus, j := 0, 3
	for i, u := range d.Enemies {
		if i+1 == q.Ban {
			continue
		}
		if i+1 == q.Focus {
			focus = j
		}
		b.Units[j] = u
		j++
	}
	var hp [6]int
	for i, u := range b.Units {
		hp[i] = 100 + u.Power/50
	}
	b.Frames = append(b.Frames, hp)
	for turn := 1; turn <= 25; turn++ {
		var hits [6]int
		for i, u := range b.Units {
			if hp[i] == 0 {
				continue
			}
			start := 0
			if i < 3 {
				start = 3
			}
			target := -1
			for k := start; k < start+3; k++ {
				if hp[k] > 0 && (target < 0 || hp[k] < hp[target]) {
					target = k
				}
			}
			if i < 3 && hp[focus] > 0 {
				target = focus
			}
			atk := 16 + u.Power/300
			switch u.Class {
			case 2, 5:
				for k := start; k < start+3; k++ {
					if k != target {
						hits[k] += atk / 4
					}
				}
			case 3, 6:
				if turn%3 == 0 {
					atk *= 2
				}
			}
			hits[target] += atk
		}
		for i, v := range hits {
			if c := b.Units[i].Class; c == 1 || c == 4 {
				v = v * 3 / 4
			}
			hp[i] = max(0, hp[i]-v)
		}
		b.Frames = append(b.Frames, hp)
		a, z := hp[0]+hp[1]+hp[2], hp[3]+hp[4]+hp[5]
		if a == 0 || z == 0 || turn == 25 {
			b.Win = a > z
			break
		}
	}
	return b
}
