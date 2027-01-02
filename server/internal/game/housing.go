package game

import (
	"encoding/json"
	"fmt"
	"math/bits"
	"os"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type houseTier struct {
	Name  string `json:"name"`
	Price int    `json:"price"`
	Slots int    `json:"slots"`
	Bonus int    `json:"bonus"`
}
type furniture struct {
	Name  string `json:"name"`
	Price int    `json:"price"`
}
type HousingConfig struct {
	Seconds   int
	Tiers     []houseTier
	Furniture []furniture
}

func (c *Content) loadHousing(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	r := &c.Housing
	if err := readYAML(path, r); err != nil {
		return err
	}
	if len(r.Tiers) != 3 || len(r.Furniture) != 6 || r.Seconds < 1 || r.Seconds > 86400 {
		return fmt.Errorf("housing.yaml: expected three tiers, six furnishings and valid duration")
	}
	slots := 0
	for _, v := range r.Tiers {
		if v.Name == "" || v.Price < 1 || v.Price > 10000000 || v.Slots <= slots || v.Slots > len(r.Furniture) || v.Bonus < 1 || v.Bonus > 20 {
			return fmt.Errorf("housing.yaml: invalid tier %s", v.Name)
		}
		slots = v.Slots
	}
	for _, v := range r.Furniture {
		if v.Name == "" || v.Price < 1 || v.Price > 10000000 {
			return fmt.Errorf("housing.yaml: invalid furniture %s", v.Name)
		}
	}
	return nil
}

func (r HousingConfig) restMultiplier(e *Entity, now time.Time, mult float64) float64 {
	g := e.ach.Garden
	if r.Seconds > 0 && g.RestUntil > now.Unix() {
		return mult * float64(100+g.RestBonus) / 100
	}
	return mult
}

var greetings = [...]string{"愿你四季丰收", "新居真漂亮", "下次一起冒险吧"}

// Each wing requires both estate space and gardening experience. The two
// matching furnishings power it without changing the ordinary rest bonus.
func roomActive(h *store.House, level, room int) bool {
	mask := 3 << (2 * (room - 1))
	return h.Tier >= room && level >= room && h.Placed&mask == mask
}

func signHouse(e *Entity, h *store.House, q proto.HousingRequest, now time.Time) (string, bool) {
	if q.Peer == "" || h.Tier == 0 || q.ID < 1 || q.ID > len(greetings) {
		return "请选择好友住宅与祝福", false
	}
	day := dailyDate(now)
	if e.ach.Garden.GreetingDay == day {
		return "今天已经留言", false
	}
	e.ach.Garden.GreetingDay = day
	copy(h.Book[1:], h.Book[:len(h.Book)-1])
	h.Book[0] = store.Greeting{Name: e.Name, Day: day, Text: greetings[q.ID-1]}
	return "祝福已送达", true
}

// Alternating pieces span all three rooms. Only placed pieces count.
func setBonus(h *store.House) int {
	bonus := 0
	for _, mask := range []int{0b010101, 0b101010} {
		if h.Placed&mask == mask {
			bonus += 2
		}
	}
	return bonus
}

// The host's proceeds stay in public farm storage until claimed; a guest
// never needs to edit an offline (or concurrently online) host's player.
func teaVisit(e *Entity, h *store.House, q proto.HousingRequest, now time.Time) (string, bool) {
	g := &e.ach.Garden
	if h.Tier == 0 {
		return "入住后开放茶会", false
	}
	switch q.Action {
	case "serve":
		if h.Tea != 0 || g.Herbs < 3 {
			return "请先待客完毕并备好 3 药草", false
		}
		g.Herbs -= 3
		h.Tea = 3
		return "已备好三杯花茶", true
	case "drink":
		if q.Peer == "" || h.Tea <= 0 || g.TeaDay == dailyDate(now) {
			return "仅可每日在好友家饮茶一次", false
		}
		g.TeaDay = dailyDate(now)
		g.Pollen++
		g.Friendship += 2
		h.Tea--
		h.Tips++
		h.LastGuest = e.Name
		return "饮茶成功 · 花粉 +1 · 友情点 +2", true
	case "collect":
		if h.Tips <= 0 {
			return "暂无回礼", false
		}
		n := h.Tips
		h.Tips = 0
		g.Pollen += n
		return fmt.Sprintf("收到回礼 · 花粉 +%d", n), true
	}
	return msgBadPayload, false
}

// Stage the private timed effect and payment alongside the public house.
func (r HousingConfig) change(e *Entity, h *store.House, q proto.HousingRequest, now time.Time) (string, bool) {
	if q.Action == "buy" {
		if q.ID != h.Tier+1 || q.ID > len(r.Tiers) {
			return "请按顺序升级", false
		}
		tier := r.Tiers[q.ID-1]
		if e.Gold < tier.Price {
			return "金币不足", false
		}
		e.Gold -= tier.Price
		h.Tier++
		return "已入住" + tier.Name, true
	}
	if h.Tier == 0 {
		return "请先购置住宅", false
	}
	t := r.Tiers[h.Tier-1]
	count := bits.OnesCount(uint(h.Placed))
	if q.Action == "rest" {
		g := &e.ach.Garden
		if g.RestUntil > now.Unix() {
			return "休息效果尚未结束", false
		}
		g.RestUntil = now.Unix() + int64(r.Seconds)
		g.RestBonus = t.Bonus + count + setBonus(h)
		return "休息完毕，精力充沛", true
	}
	if q.ID < 1 || q.ID > len(r.Furniture) {
		return msgBadPayload, false
	}
	mask := 1 << (q.ID - 1)
	item := r.Furniture[q.ID-1]
	switch q.Action {
	case "place":
		if h.Placed&mask != 0 || count >= t.Slots {
			return "已摆放或空间不足", false
		}
		if h.Owned&mask == 0 {
			if e.Gold < item.Price {
				return "金币不足", false
			}
			e.Gold -= item.Price
			h.Owned |= mask
		}
		h.Placed |= mask
		return "已摆放" + item.Name, true
	case "remove":
		if h.Placed&mask == 0 {
			return "尚未摆放", false
		}
		h.Placed &^= mask
		return "已收起" + item.Name, true
	}
	return msgBadPayload, false
}

func (w *World) housingReply(b *friendBook, e *Entity, q proto.HousingRequest, now time.Time) (map[string]any, bool) {
	b.Lock()
	defer b.Unlock()
	owner, friends := b.gardenOwner(e, q.Peer)
	if q.Peer != "" && (owner == e.AccountID || (q.Action != "info" && q.Action != "sign" && q.Action != "drink")) {
		return map[string]any{"msg": "仅可参观好友住宅、饮茶或留言"}, false
	}
	r := w.content.Housing
	f, err := b.db.LoadFarm(owner)
	h := &f.House
	fail := map[string]any{"msg": "住宅暂不可用"}
	if err != nil || h.Tier < 0 || h.Tier > len(r.Tiers) {
		return fail, false
	}
	msg, changed := "", false
	if q.Action != "info" {
		if e.Dead || w.trades[e.ID] != nil {
			return map[string]any{"msg": "死亡或交易期间无法操作"}, false
		}
		next := *e
		switch q.Action {
		case "sign":
			msg, changed = signHouse(&next, h, q, now)
		case "serve", "drink", "collect":
			msg, changed = teaVisit(&next, h, q, now)
		default:
			msg, changed = r.change(&next, h, q, now)
			if w.content.Farm.Levelup > 0 {
				h.Level = w.content.Farm.level(next.ach.Garden)
			}
		}
		if changed {
			if b.db.SaveFarm(owner, f, w.snapshotPlayer(&next)) != nil {
				return fail, false
			}
			*e = next
		}
	}
	if q.Peer != "" {
		h.Owned = h.Placed
		h.Tips = 0
	}
	g := e.ach.Garden
	if q.Peer == "" && w.content.Farm.Levelup > 0 {
		h.Level = w.content.Farm.level(g)
	}
	h.Level = max(1, h.Level)
	return map[string]any{
		"setBonus": setBonus(h), "drank": g.TeaDay == dailyDate(now), "pollen": g.Pollen, "herbs": g.Herbs,
		"greetings": greetings, "signed": g.GreetingDay == dailyDate(now), "msg": msg, "peer": q.Peer, "friends": friends, "house": h, "gold": e.Gold, "tiers": r.Tiers, "furniture": r.Furniture, "seconds": r.Seconds, "left": max(int64(0), g.RestUntil-now.Unix()), "bonus": g.RestBonus}, changed
}

func (w *World) onHousing(s *net.Session, f proto.Frame) {
	var q proto.HousingRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		q = proto.HousingRequest{}
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil {
			return
		}
		if w.realm == nil || w.realm.friends == nil || w.content == nil || w.content.Housing.Seconds == 0 {
			w.send(e, proto.CmdS2CHousing, f.Seq, map[string]string{"msg": "住宅暂未开放"})
			return
		}
		gold := e.Gold
		reply, _ := w.housingReply(w.realm.friends, e, q, time.Now())
		w.send(e, proto.CmdS2CHousing, f.Seq, reply)
		if gold != e.Gold {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
	})
}
