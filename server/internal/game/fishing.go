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

type FishingConfig struct {
	Cap, Levelup, Window, Upgrade, ChestPct, ChestGold int
	Spots                                              []struct {
		Map, Name string
		X, Y      int
	}
	Species []struct {
		Name            string
		Min, Max, Price int
	}
}

func (c *Content) loadFishing(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) && c.Items[tplTreasure].Name == "" {
		return nil
	}
	r := &c.Fishing
	if err := readYAML(path, r); err != nil {
		return err
	}
	if len(r.Spots) == 0 || len(r.Species) != 4 || r.Cap < 1 || r.Cap > 100 ||
		r.Levelup < 1 || r.Levelup > 100 || r.Window < 300 || r.Window > 1500 ||
		r.Upgrade < 1 || r.Upgrade > 1000000 || r.ChestPct < 0 || r.ChestPct > 100 ||
		r.ChestGold < 1 || r.ChestGold > 1000000 {
		return fmt.Errorf("fishing.yaml: invalid rules")
	}
	for _, s := range r.Spots {
		if s.Map == "" || s.Name == "" || s.X < 0 || s.Y < 0 {
			return fmt.Errorf("fishing.yaml: invalid spot")
		}
	}
	for _, s := range r.Species {
		if s.Name == "" || s.Min < 1 || s.Max < s.Min || s.Max > 1000000 || s.Price < 1 || s.Price > 1000000 {
			return fmt.Errorf("fishing.yaml: invalid species")
		}
	}
	return nil
}

// Only the world loop owns the bite; disconnects forfeit the paid cast.
type fishingCast struct {
	spot             int
	start, open, end time.Time
}
type fishingRequest struct {
	Action  string
	Species int
}

func (r FishingConfig) level(f store.Fishing) int { return min(10, 1+f.Catches/r.Levelup) }

const fishingRadius = 2

// A negative distance points to the default destination on another map.
func (w *World) fishingHint(e *Entity) (index, distance int) {
	distance = -1
	for i, p := range w.content.Fishing.Spots {
		if p.Map != w.mapID {
			continue
		}
		d := chebyshevXY(p.X, p.Y, e.X, e.Y)
		if distance < 0 || d < distance {
			index, distance = i, d
		}
	}
	return
}

func (w *World) fishingSpot(e *Entity) int {
	for i, s := range w.content.Fishing.Spots {
		if w.mapID == s.Map && chebyshevXY(e.X, e.Y, s.X, s.Y) <= fishingRadius {
			return i
		}
	}
	return -1
}

func (r FishingConfig) fishSpecies(f store.Fishing, roll int) int {
	roll += r.level(f) - 1 + 3*f.Rod
	i := 0
	for _, threshold := range []int{55, 85, 98} {
		if roll >= threshold {
			i++
		}
	}
	return i
}

// Basis points per successful reel, including the chest roll before species.
func (r FishingConfig) catchOdds(f store.Fishing) [4]int {
	var odds [4]int
	for roll := range 100 {
		odds[r.fishSpecies(f, roll)] += 100 - r.ChestPct
	}
	return odds
}

func (w *World) rollFish(f store.Fishing) (int, int) {
	r := w.content.Fishing
	i := r.fishSpecies(f, w.rollIntn(100))
	s := r.Species[i]
	return i, s.Min + w.rollIntn(s.Max-s.Min+1)
}
func (w *World) fish(e *Entity, q fishingRequest, now time.Time) string {
	r := w.content.Fishing
	if !now.Before(e.cast.end) {
		e.cast = fishingCast{}
	}
	if q.Action == "info" {
		return ""
	}
	if e.Dead || w.instance || w.trades[e.ID] != nil || petrified(e, now) {
		return "当前状态无法钓鱼"
	}
	next := *e
	f := &next.ach.Fishing
	if f.Day != dailyDate(now) {
		f.Day, f.Used = dailyDate(now), 0
	}
	msg := ""
	gold := 0
	var score store.WeeklyScore
	switch q.Action {
	case "cast":
		spot := w.fishingSpot(e)
		if spot < 0 {
			return "请先靠近钓点（2 格内）"
		}
		if !e.cast.end.IsZero() {
			return "已经抛竿"
		}
		if f.Used >= r.Cap {
			return "今日抛竿次数已用完"
		}
		f.Used++
		next.cast = fishingCast{spot: spot}
	case "reel":
		c := e.cast
		// Even an early attempt consumes the bite. Never trust client time.
		e.cast, next.cast = fishingCast{}, fishingCast{}
		if c.end.IsZero() {
			return "鱼已脱钩，请重新抛竿"
		}
		if w.fishingSpot(e) != c.spot {
			return "离开钓点，鱼儿逃走了"
		}
		if now.Before(c.open) {
			return "收竿太早，鱼儿逃走了"
		}
		if w.rollIntn(100) < r.ChestPct {
			gold = r.ChestGold
			msg = "钓到沉没宝箱"
		} else {
			i, g := w.rollFish(*f)
			f.Stock[i]++
			f.Catches++
			score.Fish = g
			msg = fmt.Sprintf("钓到%s  ·  %d g", r.Species[i].Name, g)
			if g > f.Best[i] {
				f.Best[i] = g
				msg += "  ·  新纪录！"
			}
		}
	case "upgrade":
		if f.Rod >= 3 || r.level(*f) < f.Rod+2 {
			return "鱼竿已满级或钓鱼等级不足"
		}
		cost := r.Upgrade * (1 + f.Rod)
		if next.Gold < cost {
			return "金币不足"
		}
		next.Gold -= cost
		f.Rod++
		msg = "升级成功，收竿时间延长 0.1 秒"
	case "sell", "cook":
		i := q.Species - 1
		if i < 0 || i >= len(f.Stock) || f.Stock[i] < 1 {
			return "没有这种鱼"
		}
		f.Stock[i]--
		if q.Action == "sell" {
			gold = r.Species[i].Price
			msg = "出售成功"
		} else {
			if next.ach.Garden.FoodUntil > now.Unix() {
				return "料理效果尚未结束"
			}
			next.ach.Garden.FoodUntil = now.Unix() + int64(w.content.Farm.Seconds)
			msg = "烤鱼已食用"
		}
	default:
		return msgBadPayload
	}
	if gold > 0 {
		balance, ok := addGold(next.Gold, gold)
		if !ok {
			return "金币已达上限"
		}
		next.Gold = balance
		next.ach.Earned += gold
		msg += fmt.Sprintf("  ·  金币 +%d", gold)
	}
	if err := w.persistWeekly(&next, now, score); err != nil {
		return "保存失败，请重试"
	}
	if q.Action == "cast" {
		start := now.Add(300 * time.Millisecond)
		open := start.Add(time.Duration(900+w.rollIntn(1500)) * time.Millisecond)
		next.cast = fishingCast{next.cast.spot, start, open, open.Add(time.Duration(r.Window+100*f.Rod) * time.Millisecond)}
	}
	*e = next
	return msg
}

func (w *World) onFishing(s *net.Session, frame proto.Frame) {
	var q fishingRequest
	if json.Unmarshal(frame.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil || w.content == nil || w.content.Fishing.Cap == 0 {
			return
		}
		before := e.Gold
		msg := w.fish(e, q, time.Now())
		if e.Gold != before {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
		r, f, c := w.content.Fishing, e.ach.Fishing, e.cast
		now := time.Now()
		local := now.In(shanghai)
		reset := time.Date(local.Year(), local.Month(), local.Day()+1, 0, 0, 0, 0, shanghai)
		left := r.Cap
		if f.Day == dailyDate(now) {
			left -= f.Used
		}
		board := []proto.RankEntry{}
		if w.realm != nil && w.realm.ranks != nil {
			b := w.realm.ranks
			b.mu.RLock()
			board = append(board, b.fish...)
			b.mu.RUnlock()
		}
		hint, distance := w.fishingHint(e)
		p := r.Spots[hint]
		var elapsed int64
		if !c.start.IsZero() {
			elapsed = now.Sub(c.start).Milliseconds()
		}
		w.send(e, proto.CmdS2CFishing, frame.Seq, map[string]any{
			"msg": msg, "near": distance >= 0 && distance <= fishingRadius, "distance": distance, "radius": fishingRadius,
			"spot": fmt.Sprintf("%s  (%d, %d)", p.Name, p.X, p.Y), "left": left, "level": r.level(f), "rod": f.Rod + 1, "cost": r.Upgrade * (1 + f.Rod), "progress": f.Catches % r.Levelup, "goal": r.Levelup,
			"elapsed": elapsed, "open": c.open.Sub(c.start).Milliseconds(), "end": c.end.Sub(c.start).Milliseconds(),
			"bonus": w.content.Farm.Bonus, "seconds": w.content.Farm.Seconds, "food": max(0, e.ach.Garden.FoodUntil-now.Unix()), "stock": f.Stock, "best": f.Best, "species": r.Species, "board": board,
			"cap": r.Cap, "resetIn": reset.Unix() - now.Unix(), "odds": r.catchOdds(f), "chestPct": r.ChestPct, "chestGold": r.ChestGold,
			"contest": w.fishContest(e.AccountID, now),
			"season":  w.fishSeasonBoard(e.AccountID, now),
		})
	})
}
