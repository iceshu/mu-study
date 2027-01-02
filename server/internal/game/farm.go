package game

import (
	"encoding/json"
	"fmt"
	"os"
	"slices"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type crop struct {
	Name  string `json:"name"`
	Price int    `json:"price"`
	Grow  int    `json:"grow"`
	Yield int    `json:"yield"`
}

const commonSeeds = 3

var crosses = [...]struct {
	crop          crop
	parents       [2]int // one-based seed IDs
	level, pollen int
}{
	{crop{"月星兰", 0, 600, 16}, [2]int{1, 2}, 2, 0},
	{crop{"炎星莲", 0, 1800, 36}, [2]int{2, 3}, 3, 0},
	{crop{"曙光芙蓉", 0, 2700, 88}, [2]int{4, 5}, 4, 1},
}

func seedLevel(id int) int {
	if id <= commonSeeds {
		return id
	}
	return crosses[id-commonSeeds-1].level
}

type FarmConfig struct {
	Drop, Expand, Limit, Levelup, Water, Potion, Food, Seconds, Bonus int
	Crops                                                             []crop
}

func (c *Content) loadFarm(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	r := &c.Farm
	if err := readYAML(path, r); err != nil {
		return err
	}
	if len(r.Crops) != commonSeeds || r.Water >= 100 || r.Bonus > 100 || c.Items[101].Type != "hp" {
		return fmt.Errorf("farm.yaml: invalid crops or recipes")
	}
	for _, n := range []int{r.Drop, r.Expand, r.Limit, r.Levelup, r.Water, r.Potion, r.Food, r.Seconds, r.Bonus} {
		if n < 1 || n > 1000000 {
			return fmt.Errorf("farm.yaml: invalid economy")
		}
	}
	for _, v := range r.Crops {
		if v.Name == "" || v.Price < 1 || v.Price > 1000000 || v.Grow < 100 || v.Grow > 604800 || v.Yield < 2 || v.Yield > 1000 {
			return fmt.Errorf("farm.yaml: invalid crop %s", v.Name)
		}
	}
	for _, cross := range crosses {
		r.Crops = append(r.Crops, cross.crop)
	}
	return nil
}
func (r FarmConfig) foodMultiplier(e *Entity, now time.Time, mult float64) float64 {
	if e.ach.Garden.FoodUntil > now.Unix() {
		return mult * float64(100+r.Bonus) / 100
	}
	return mult
}

type FarmHelpConfig struct {
	Limit, Water, Points, Cost, Herbs int
}

func (c *Content) loadFarmHelp(path string) error {
	r := &c.FarmHelp
	if err := readYAML(path, r); err != nil {
		return err
	}
	if r.Water < 1 || r.Water+c.Farm.Water >= 100 || r.Limit < 1 || r.Limit > 100 || r.Points < 1 || r.Points > 999 || r.Cost < 1 || r.Cost > 999 || r.Herbs < 1 || r.Herbs > 999 {
		return fmt.Errorf("farmhelp.yaml: invalid growth or exchange rules")
	}
	return nil
}

func (r FarmHelpConfig) left(g store.Garden, now time.Time) int {
	if g.HelpDay != dailyDate(now) {
		return r.Limit
	}
	return max(0, r.Limit-g.Helped)
}

type farmRequest struct {
	Action, Peer string
	Plot, Seed   int
}

func (r FarmConfig) level(g store.Garden) int { return 1 + g.Harvests/r.Levelup }
func (r FarmConfig) left(g store.Garden, now time.Time) int {
	if g.Day != dailyDate(now) {
		return r.Limit
	}
	return max(0, r.Limit-g.Taken)
}

// Only mutate staged values. One theft per crop, leaving at least one herb.
func (w *World) farmAction(e *Entity, f *store.Farm, q farmRequest, now time.Time) (string, bool) {
	r := w.content.Farm
	g := &e.ach.Garden
	if q.Action == "info" {
		return "", false
	}
	if e.Dead || w.trades[e.ID] != nil {
		return "死亡或交易期间无法操作", false
	}
	h := w.content.FarmHelp
	if q.Action == "exchange" {
		if h.Cost <= 0 || g.Friendship < h.Cost {
			return "友情点不足", false
		}
		g.Friendship -= h.Cost
		g.Herbs += h.Herbs
		return fmt.Sprintf("兑换成功 · 药草 +%d", h.Herbs), true
	}
	if (q.Peer != "") != (q.Action == "steal" || q.Action == "help") || q.Plot < 0 || q.Plot >= f.Count {
		return msgBadPayload, false
	}
	p := &f.Plots[q.Plot]
	switch q.Action {
	case "expand":
		if f.Count == len(f.Plots) {
			return "土地已满", false
		}
		if e.Gold < r.Expand {
			return "金币不足", false
		}
		e.Gold -= r.Expand
		f.Count++
		return "已开垦新地块", true
	case "buy", "plant", "breed":
		level := r.level(*g)
		if q.Seed < 1 || q.Seed > len(r.Crops) || seedLevel(q.Seed) > level {
			return "种子未解锁", false
		}
		i := q.Seed - 1
		c := r.Crops[i]
		if q.Action == "breed" {
			if q.Seed <= commonSeeds {
				return "请选择稀有品种", false
			}
			recipe := crosses[i-commonSeeds]
			a, b := recipe.parents[0]-1, recipe.parents[1]-1
			if g.Pollen < recipe.pollen {
				return "花粉不足 · 去住宅饮茶或领取回礼", false
			}
			if g.Seeds[a] < 1 || g.Seeds[b] < 1 {
				return "亲本种子不足", false
			}
			g.Pollen -= recipe.pollen
			g.Seeds[a]--
			g.Seeds[b]--
			n := 1
			if roomActive(&f.House, level, 3) {
				n++
			}
			g.Seeds[i] += n
			return fmt.Sprintf("杂交成功 · %s种子 +%d", c.Name, n), true
		}
		if q.Action == "buy" {
			if q.Seed > commonSeeds {
				return "稀有种子只能杂交获得", false
			}
			if e.Gold < c.Price {
				return "金币不足", false
			}
			e.Gold -= c.Price
			g.Seeds[i]++
			return c.Name + "种子 +1", true
		}
		if p.Seed != 0 || g.Seeds[i] < 1 {
			return "请选择空地并备好种子", false
		}
		g.Seeds[i]--
		// Snapshot room effects so moving furniture cannot alter an existing crop.
		grow, extra := c.Grow, 0
		if roomActive(&f.House, level, 1) {
			grow -= grow / 10
		}
		if roomActive(&f.House, level, 2) {
			extra = 2
		}
		*p = store.Plot{Seed: q.Seed, Ready: now.Unix() + int64(grow), Extra: extra}
		return "已种下" + c.Name, true
	case "help":
		if p.Seed == 0 || p.Helper != "" || p.Ready <= now.Unix() {
			return "仅可为生长中的作物互助一次", false
		}
		if h.left(*g, now) == 0 {
			return "今日互助次数已用完", false
		}
		if g.HelpDay != dailyDate(now) {
			g.HelpDay, g.Helped = dailyDate(now), 0
		}
		p.Helper = e.Name
		p.Ready = max(now.Unix(), p.Ready-int64(r.Crops[p.Seed-1].Grow*h.Water/100))
		g.Helped++
		g.Friendship += h.Points
		f.Notice = fmt.Sprintf("%s 帮你的 %d 号地浇了水", e.Name, q.Plot+1)
		return fmt.Sprintf("互助浇水成功 · 友情点 +%d", h.Points), true
	case "water":
		if p.Seed == 0 || p.Watered || p.Ready <= now.Unix() {
			return "无需浇水", false
		}
		p.Watered = true
		p.Ready = max(now.Unix(), p.Ready-int64(r.Crops[p.Seed-1].Grow*r.Water/100))
		return fmt.Sprintf("浇水成功 · 生长期缩短 %d%%", r.Water), true
	case "harvest", "steal":
		if p.Seed == 0 || p.Ready > now.Unix() {
			return "尚未成熟", false
		}
		if q.Action == "steal" {
			if p.Thief != "" || r.left(*g, now) == 0 {
				return "已被采摘或今日次数用完", false
			}
			if g.Day != dailyDate(now) {
				g.Day = dailyDate(now)
				g.Taken = 0
			}
			g.Taken++
			g.Herbs++
			p.Thief = e.Name
			f.Notice = fmt.Sprintf("%s 摘走了 %d 号地的 1 份药草", e.Name, q.Plot+1)
			return "药草 +1", true
		}
		n := r.Crops[p.Seed-1].Yield + p.Extra
		if p.Thief != "" {
			n--
		}
		g.Herbs += n
		g.Harvests++
		f.House.Level = r.level(*g)
		*p = store.Plot{}
		return fmt.Sprintf("药草 +%d", n), true
	case "potion":
		if g.Herbs < r.Potion {
			return "药草不足", false
		}
		if !w.addItem(e, Item{TplID: 101, Count: 1}) {
			return "背包已满", false
		}
		g.Herbs -= r.Potion
		return "治疗药水 +1", true
	case "food":
		if g.Herbs < r.Food || g.FoodUntil > now.Unix() {
			return "药草不足或料理仍生效", false
		}
		g.Herbs -= r.Food
		g.FoodUntil = now.Unix() + int64(r.Seconds)
		return fmt.Sprintf("已享用药膳 · 物理与魔法倍率 +%d%%", r.Bonus), true
	}
	return msgBadPayload, false
}

// Caller holds the friend book lock through the farm read and any write.
func (b *friendBook) gardenOwner(e *Entity, peer string) (int64, []string) {
	owner := e.AccountID
	friends := []string{}
	if u := b.users[owner]; u != nil {
		for id, p := range u.pairs {
			if p.Sender == mutual && p.Blocks == 0 {
				v := b.users[id]
				friends = append(friends, v.name)
				if peer == v.name {
					owner = id
				}
			}
		}
	}
	slices.Sort(friends)
	return owner, friends
}

func (w *World) farmReply(b *friendBook, e *Entity, q farmRequest, now time.Time) (map[string]any, bool) {
	b.Lock()
	defer b.Unlock()
	owner, friends := b.gardenOwner(e, q.Peer)
	if q.Peer != "" && owner == e.AccountID {
		return map[string]any{"msg": "仅可访问好友家园"}, false
	}
	f, err := b.db.LoadFarm(owner)
	fail := map[string]any{"msg": "家园暂不可用"}
	if err != nil || f.Count < 6 || f.Count > len(f.Plots) {
		return fail, false
	}
	r := w.content.Farm
	for _, p := range f.Plots {
		if p.Seed < 0 || p.Seed > len(r.Crops) {
			return fail, false
		}
	}
	next := *e
	msg, changed := w.farmAction(&next, &f, q, now)
	if changed {
		month := ""
		if q.Action == "harvest" && len(w.content.FarmSeason) > 0 {
			month = raceMonth(now)
		}
		if err = b.db.SaveFarmWithHarvest(owner, f, w.snapshotPlayer(&next), month); err != nil {
			return fail, false
		}
		*e = next
		if owner != e.AccountID && q.Action != "exchange" {
			b.push(owner, 0, f.Notice, "", nil)
		}
	}
	notice := ""
	if owner == e.AccountID {
		notice = f.Notice
	}
	g := e.ach.Garden
	h := w.content.FarmHelp
	return map[string]any{
		"friendship": g.Friendship, "helpLeft": h.left(g, now), "helpLimit": h.Limit,
		"helpWater": h.Water, "helpPoints": h.Points, "exchangeCost": h.Cost, "exchangeHerbs": h.Herbs,
		"peer": q.Peer, "friends": friends, "plots": f.Plots[:f.Count],
		"now": now.Unix(), "msg": msg, "notice": notice,
		"pollen":      g.Pollen,
		"doubleBreed": owner == e.AccountID && roomActive(&f.House, r.level(g), 3),
		"gold":        e.Gold, "seeds": g.Seeds, "herbs": g.Herbs,
		"level": r.level(g), "xp": g.Harvests % r.Levelup, "goal": r.Levelup,
		"left": r.left(g, now), "until": g.FoodUntil, "crops": r.Crops,
		"expand": r.Expand, "potion": r.Potion, "food": r.Food,
		"seconds": r.Seconds, "bonus": r.Bonus, "drop": r.Drop,
	}, changed
}
func (w *World) onFarm(s *net.Session, f proto.Frame) {
	var q farmRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		q = farmRequest{}
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil {
			return
		}
		if w.realm == nil || w.realm.friends == nil || w.content == nil || len(w.content.Farm.Crops) == 0 {
			w.send(e, proto.CmdS2CFarm, f.Seq, map[string]string{"msg": "家园暂未开放"})
			return
		}
		now := time.Now()
		reply, changed := w.farmReply(w.realm.friends, e, q, now)
		if _, ok := reply["plots"]; ok {
			reply["season"] = w.farmSeasonBoard(e.AccountID, now)
		}
		w.send(e, proto.CmdS2CFarm, f.Seq, reply)
		if changed && (q.Action == "buy" || q.Action == "expand" || q.Action == "potion") {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
	})
}
