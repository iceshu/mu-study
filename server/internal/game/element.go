package game

import (
	"crypto/sha256"
	"encoding/json"
	"fmt"
	"maps"
	"slices"
	"strings"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

type ElementRules struct {
	Gold, Bonus int
	Weakness    map[string][]int
	byMonster   map[int]string
	names       map[string][]string
}

func (c *Content) loadElement(path string) error {
	r := &c.Element
	if err := readYAML(path, r); err != nil {
		return err
	}
	if r.Gold < 1 || r.Gold > 10000000 || r.Bonus < 1 || r.Bonus > 100 || len(r.Weakness) != 4 {
		return fmt.Errorf("invalid element rules: %s", path)
	}
	r.byMonster = make(map[int]string)
	r.names = make(map[string][]string)
	for _, key := range []string{"fire", "ice", "lightning", "poison"} {
		if len(r.Weakness[key]) == 0 {
			return fmt.Errorf("missing weakness: %s", key)
		}
		for _, id := range r.Weakness[key] {
			m, ok := c.Monsters[id]
			if !ok || m.Static || r.byMonster[id] != "" {
				return fmt.Errorf("invalid or repeated weakness: %d", id)
			}
			r.byMonster[id] = key
			r.names[key] = append(r.names[key], m.Name)
		}
	}
	return nil
}

// Like gem: and add:, element: travels with the item in every storage path.
const elementPrefix = "element:"

func (w *World) elementView(it Item) *proto.ElementView {
	if w.content == nil || w.content.Items[it.TplID].Slot != "weapon" || it.Count != 1 {
		return nil
	}
	r := &w.content.Element
	if r.Gold == 0 {
		return nil
	}
	data, _ := json.Marshal([]any{it, r.Gold, r.Bonus})
	return &proto.ElementView{Token: fmt.Sprintf("%x", sha256.Sum256(data)), Gold: r.Gold, Bonus: r.Bonus, Weakness: r.names}
}

func (w *World) tryAttune(e *Entity, q proto.AttuneReq) proto.AttuneResult {
	fail := func(msg string) proto.AttuneResult { return proto.AttuneResult{Msg: msg} }
	if e == nil || e.Kind != "player" {
		return fail(msgNotInGame)
	}
	if e.Dead || w.trades[e.ID] != nil {
		return fail("死亡或交易中无法附魔")
	}
	it := e.Equip["weapon"]
	v := w.elementView(it)
	if v == nil || v.Token != q.Token {
		return fail("武器或费用已变化，请重新选择")
	}
	if len(v.Weakness[q.Element]) == 0 {
		return fail("无效元素")
	}
	code := elementPrefix + q.Element
	if slices.Contains(it.Exc, code) {
		return fail("已附魔该元素")
	}
	if e.Gold < v.Gold {
		return fail("金币不足")
	}
	next := *e
	next.Equip = maps.Clone(e.Equip)
	it.Exc = slices.DeleteFunc(slices.Clone(it.Exc), func(s string) bool { return strings.HasPrefix(s, elementPrefix) })
	it.Exc = append(it.Exc, code)
	next.Equip["weapon"] = it
	next.Gold -= v.Gold
	if w.persistBag(&next) != nil {
		return fail("保存失败，请重试")
	}
	*e = next
	return proto.AttuneResult{OK: true, Msg: "元素附魔成功"}
}

func (w *World) onAttune(sess *net.Session, f proto.Frame) {
	var q proto.AttuneReq
	if json.Unmarshal(f.Payload, &q) != nil {
		_ = sess.Send(proto.CmdS2CAttuneResult, f.Seq, proto.AttuneResult{Msg: msgBadPayload})
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(sess)
		res := w.tryAttune(e, q)
		_ = sess.Send(proto.CmdS2CAttuneResult, f.Seq, res)
		if res.OK {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
	})
}

func (w *World) elementalDamage(a, t *Entity, amount int) (int, string) {
	if w.content != nil && a != nil && a.Kind == "player" && t.Kind == "monster" {
		r := &w.content.Element
		if key := r.byMonster[t.TplID]; key != "" && slices.Contains(a.Equip["weapon"].Exc, elementPrefix+key) {
			return amount + max(1, amount*r.Bonus/100), key
		}
	}
	return amount, ""
}
