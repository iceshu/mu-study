package game

import (
	"encoding/json"
	"mirserver/internal/proto"
	"mirserver/internal/store"
	"time"
)

type fiveState struct {
	store.FiveBoard
	Month string `json:"month"`
	Daily int    `json:"daily"`
	Stake int    `json:"stake"`
	Gold  int    `json:"gold"`
	Msg   string `json:"msg,omitempty"`
}
type fiveBattle struct {
	Units  [10]trioUnit `json:"units"`
	Frames [][10]int    `json:"frames"`
}

// Both teams commit a formation: assault, shield or flank. Flank beats
// shield, shield beats assault, assault beats flank. Casualties fire this turn.
func (b *fiveBattle) resolve(formation [2]int, roll func(int) int) int {
	var hp [10]int
	for i, u := range b.Units {
		hp[i] = 150 + u.Power/40
	}
	b.Frames = append(b.Frames, hp)
	for turn := 1; turn <= 25; turn++ {
		var damage [10]int
		for i, u := range b.Units {
			if hp[i] == 0 {
				continue
			}
			side := i / 5
			start := (1 - side) * 5
			f := formation[side]
			other := formation[1-side]
			target := -1
			for j := start; j < start+5; j++ {
				if hp[j] == 0 {
					continue
				}
				if target < 0 || (f == 1 && hp[j] < hp[target]) || (f == 3 && b.Units[j].Power > b.Units[target].Power) {
					target = j
				}
			}
			atk := (18 + u.Power/250) * (80 + roll(41)) / 100
			if f%3+1 == other {
				atk = atk * 3 / 4
			}
			if f == 2 && turn%2 == 0 {
				atk += atk / 4
			}
			switch u.Class {
			case 2, 5:
				for j := start; j < start+5; j++ {
					if j != target {
						damage[j] += atk / 5
					}
				}
			case 3, 6:
				if turn%3 == 0 {
					atk *= 2
				}
			}
			damage[target] += atk
		}
		var total [2]int
		for i, d := range damage {
			if c := b.Units[i].Class; c == 1 || c == 4 {
				d = d * 3 / 4
			}
			hp[i] = max(0, hp[i]-d)
			total[i/5] += hp[i]
		}
		b.Frames = append(b.Frames, hp)
		if total[0] == 0 || total[1] == 0 || turn == 25 {
			if total[0] > total[1] {
				return 1
			}
			return 2
		}
	}
	return 2
}

func (w *World) fiveAction(db *store.SQLiteStore, e *Entity, q proto.ArenaRequest, now time.Time) fiveState {
	month, day := ladderSeason(now), dailyDate(now)
	prev := now.In(shanghai)
	prev = time.Date(prev.Year(), prev.Month(), 0, 0, 0, 0, 0, shanghai)
	s := fiveState{Month: month, Daily: store.FiveDaily, Stake: store.FiveStake, Gold: e.Gold}
	if db.SettleFive(now.Unix()) != nil {
		s.Msg = "结算暂不可用"
		return s
	}
	read := func() bool {
		b, err := db.FiveBoard(e.AccountID, month, ladderSeason(prev), day, now.Unix())
		if err != nil {
			s.Msg = "排位榜暂不可用"
			return false
		}
		s.FiveBoard = b
		return true
	}
	if !read() || q.Action == "five" {
		return s
	}
	if w.instance || e.Dead || w.trades[e.ID] != nil || e.AccountID <= 0 {
		s.Msg = "请先复活、离开副本或结束交易"
		return s
	}
	switch q.Action {
	case "fiveStart":
		if q.Month != month || q.Revision != s.Revision || s.Used >= s.Daily || q.Focus < 1 || q.Focus > 3 {
			s.Msg = "请核对阵型、今日场次及赛季"
			return s
		}
		d, err := w.dealTrio(db, e)
		if err != nil {
			s.Msg = "请先登记竞技场镜像"
			return s
		}
		b := fiveBattle{}
		b.Units[0] = d.Captain
		copy(b.Units[1:5], d.Allies[:])
		copy(b.Units[6:], d.Enemies[:])
		b.Units[5] = trioUnit{"守擂者", 1 + w.rollIntn(3), max(1, d.Captain.Power*(90+w.rollIntn(21))/100)}
		winner := b.resolve([2]int{q.Focus, 1 + w.rollIntn(3)}, w.rollIntn)
		delta := -min(8, s.Points)
		if winner == 1 {
			delta = 20
		}
		raw, err := json.Marshal(b)
		if err != nil || db.StartFive(e.AccountID, e.Name, month, day, q.Revision, delta, winner, now.Unix()+30, raw) != nil {
			s.Msg = "已有比赛或排位已更新"
			return s
		}
		s.Msg = "已开赛 · 竞猜封盘后公布战报"
	case "fiveBet":
		if q.Fee != s.Stake || e.Gold < s.Stake {
			s.Msg = "金币不足或金额已变更"
			return s
		}
		if db.BetFive(w.snapshotPlayer(e), q.Target, q.Focus, now.Unix()) != nil {
			s.Msg = "仅限旁观者，封盘前每场一次"
			return s
		}
		e.Gold -= s.Stake
		e.dirty = true
		s.Gold = e.Gold
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		s.Msg = "竞猜成功 · 命中后双倍寄往邮箱"
	}
	read()
	return s
}
