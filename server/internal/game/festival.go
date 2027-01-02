package game

import (
	"fmt"
	"os"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type festivalConfig struct {
	Name, Start, End string
	Gold, Lanterns   []int
	Offers           []struct{ ID, Item, Count, Cost, Stock int }
}

func (c *Content) loadFestival(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	f := &c.Festival
	if err := readYAML(path, f); err != nil {
		return err
	}
	_, startErr := time.Parse(time.DateOnly, f.Start)
	_, endErr := time.Parse(time.DateOnly, f.End)
	if startErr != nil || endErr != nil || f.Start >= f.End || f.Name == "" {
		return fmt.Errorf("festival.yaml: invalid window")
	}
	if len(c.Daily.Signin) != 7 || len(f.Gold) != 7 || len(f.Lanterns) != 7 || len(f.Offers) != len(store.FestivalProgress{}.Bought) {
		return fmt.Errorf("festival.yaml: invalid calendar or catalog size")
	}
	for i, g := range f.Gold {
		if g < 1 || g > 1000000 || f.Lanterns[i] < 1 || f.Lanterns[i] > 100 {
			return fmt.Errorf("festival.yaml: invalid day %d", i+1)
		}
	}
	for i, o := range f.Offers {
		gem := o.Item == tplBless || o.Item == tplSoul || o.Item == tplChaos
		if o.ID != i+1 || !gem || c.Items[o.Item].Name == "" || o.Count < 1 || o.Count > 10 ||
			o.Stock < 1 || o.Stock > 100 || o.Cost < 1 || o.Cost > 1000 {
			return fmt.Errorf("festival.yaml: invalid offer %d", i+1)
		}
	}
	return nil
}

// Checkpoint at login. Staying online past Shanghai midnight counts too;
// claiming (or skipping) a gift never affects the next day's streak.
func (w *World) recordLogin(e *Entity, now time.Time) {
	if w.content == nil || len(w.content.Festival.Gold) == 0 {
		return
	}
	f, p := w.content.Festival, &e.ach.Festival
	date := dailyDate(now)
	if p.Date >= date {
		return
	}
	if p.Date != dailyDate(now.In(shanghai).AddDate(0, 0, -1)) {
		p.Days = 0
	}
	p.Date, p.Days, p.Claimed = date, p.Days+1, false
	if date >= f.Start && p.Season != f.Start {
		p.Season, p.Lanterns, p.Bought = f.Start, 0, [3]int{}
	}
	e.dirty = true
}

func (w *World) fillFestival(e *Entity, now time.Time, s *proto.DailyState) {
	f := w.content.Festival
	if len(f.Gold) == 0 {
		return
	}
	w.recordLogin(e, now)
	p := e.ach.Festival
	if p.Date != s.Date {
		return
	}
	v := &proto.FestivalState{
		Name: f.Name, Start: f.Start, End: f.End, Open: s.Date >= f.Start && s.Date < f.End,
		Days: p.Days, Day: (p.Days-1)%len(f.Gold) + 1, Claimed: p.Claimed,
		Gold: f.Gold, Lanterns: f.Lanterns,
	}
	if p.Season == f.Start {
		v.Balance = p.Lanterns
	}
	for i, o := range f.Offers {
		bought := 0
		if p.Season == f.Start {
			bought = p.Bought[i]
		}
		v.Offers = append(v.Offers, proto.FestivalOffer{
			ID: o.ID, Name: w.content.Items[o.Item].Name, Count: o.Count,
			Cost: o.Cost, Left: max(0, o.Stock-bought), Bought: bought,
		})
	}
	if w.journeyEnabled() {
		c := w.content.Comeback
		v.BoostSeconds, v.ExpPct, v.OfflineDays, v.CooldownDays = w.boostRemaining(e, now), c.ExpPct, c.Offline, c.Cooldown
	}
	s.Festival = v
}

// Called only on claimDaily's disposable snapshot, after checking the date.
func (w *World) stageFestival(e *Entity, v *proto.FestivalState, q proto.DailyClaim) proto.DailyResult {
	if v == nil {
		return proto.DailyResult{Msg: "日历未开放"}
	}
	p := &e.ach.Festival
	if q.Kind == "login" {
		if q.ID != v.Day || p.Claimed {
			return proto.DailyResult{Msg: "非今日奖励或已领取"}
		}
		gold := v.Gold[v.Day-1]
		balance, ok := addGold(e.Gold, gold)
		if !ok {
			return proto.DailyResult{Msg: "金币已达上限"}
		}
		e.Gold, p.Claimed = balance, true
		e.ach.Earned += gold
		msg := fmt.Sprintf("金币 +%d", gold)
		if v.Open {
			n := v.Lanterns[v.Day-1]
			p.Lanterns += n
			msg += fmt.Sprintf(" · 花灯 +%d", n)
		}
		return proto.DailyResult{OK: true, Msg: msg}
	}
	if !v.Open || p.Season != v.Start {
		return proto.DailyResult{Msg: "不在兑换时间"}
	}
	if q.ID < 1 || q.ID > len(v.Offers) {
		return proto.DailyResult{Msg: "无效商品"}
	}
	i := q.ID - 1
	o := v.Offers[i]
	if q.Bought == nil || *q.Bought != o.Bought || o.Left <= 0 {
		return proto.DailyResult{Msg: "库存已变化或售罄"}
	}
	if p.Lanterns < o.Cost {
		return proto.DailyResult{Msg: "花灯不足"}
	}
	if !w.addItem(e, Item{TplID: w.content.Festival.Offers[i].Item, Count: o.Count}) {
		return proto.DailyResult{Msg: msgBagFull}
	}
	p.Lanterns -= o.Cost
	p.Bought[i]++
	return proto.DailyResult{OK: true, Msg: fmt.Sprintf("%s ×%d · 花灯 -%d", o.Name, o.Count, o.Cost)}
}
