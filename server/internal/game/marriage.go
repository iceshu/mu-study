package game

import (
	"encoding/json"
	"fmt"
	"os"
	"strings"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type MarriageConfig struct {
	Points    int    `yaml:"minIntimacy"`
	Wedding   int    `yaml:"weddingGold"`
	Proposer  string `yaml:"proposerTitle"`
	Recipient string `yaml:"recipientTitle"`
	Jump      int64  `yaml:"teleportSeconds"`
	Bonus     int    `yaml:"partyExpPercent"`
	Days      int64  `yaml:"anniversaryDays"`
	Reward    int    `yaml:"anniversaryGold"`
	Divorce   int    `yaml:"divorceGold"`
	Wait      int64  `yaml:"divorceSeconds"`
	Remarry   int64  `yaml:"remarrySeconds"`
}

func (c *Content) loadMarriage(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	m := &c.Marriage
	if err := readYAML(path, m); err != nil {
		return err
	}
	if m.Points < 1 || m.Wedding < 1 || m.Divorce < 1 || m.Jump < 1 || m.Bonus < 1 || m.Bonus > 100 || m.Days < 1 || m.Days > 3650 || m.Reward < 1 || m.Wait < 1 || m.Remarry < 1 || m.Proposer == "" || m.Recipient == "" {
		return fmt.Errorf("invalid marriage.yaml rules")
	}
	return nil
}

type proposal struct{ from, until int64 }

func (b *friendBook) initMarriage(c MarriageConfig) error {
	b.marriage = c
	b.offers = map[int64]proposal{}
	var err error
	b.bonds, err = b.db.Marriages()
	return err
}

// Copy only world-owned values. Never read a remote world's live entity.
func (u *friendUser) observe(e *Entity) { u.level, u.x, u.y, u.dead = e.Level, e.X, e.Y, e.Dead }
func (w *World) reportMarriage(e *Entity) {
	if w.realm == nil || w.realm.friends == nil || e.AccountID == 0 {
		return
	}
	b := w.realm.friends
	b.Lock()
	defer b.Unlock()
	u := b.user(e.AccountID, e.Name, 0)
	u.world = w
	u.observe(e)
}
func (w *World) coupleBonus(id int64) int {
	if w.realm == nil || w.realm.friends == nil || id == 0 {
		return 0
	}
	b := w.realm.friends
	b.Lock()
	defer b.Unlock()
	k := b.bonds[id].Partner
	v := b.users[k]
	if k != 0 && v != nil && v.session != nil && v.world == w && w.realm.parties.sameParty(id, k) {
		return b.marriage.Bonus
	}
	return 0
}
func marriageLine(m store.Marriage) string {
	if m.Partner == 0 {
		return ""
	}
	return m.Name + " 的" + m.Title
}
func (w *World) spouseLine(id int64) string {
	if w.realm == nil || w.realm.friends == nil {
		return ""
	}
	b := w.realm.friends
	b.Lock()
	defer b.Unlock()
	return marriageLine(b.bonds[id])
}
func (b *friendBook) pushMarriage(id int64, seq uint32, msg string, now int64) {
	u := b.users[id]
	c := b.marriage
	if c.Days == 0 || u == nil || u.session == nil {
		return
	}
	m := b.bonds[id]
	data := map[string]any{
		"msg": msg, "spouse": m.Name, "line": marriageLine(m), "since": m.Since,
		"minIntimacy": c.Points, "weddingGold": c.Wedding, "divorceGold": c.Divorce,
		"bonus": c.Bonus, "remarryAt": m.Remarry, "now": now, "reward": c.Reward, "days": c.Days,
	}
	if m.Partner != 0 {
		data["points"] = u.pairs[m.Partner].Points
		data["jumpAt"] = m.NextJump
		data["divorceAt"] = m.Since + c.Wait
		data["claimAt"] = m.Since + (m.Claimed+1)*86400*c.Days
		if v := b.users[m.Partner]; v != nil && v.session != nil && u.pairs[m.Partner].Blocks == 0 {
			data["online"] = true
			data["map"] = v.zone
			data["level"] = v.level
		}
	} else if p := b.offers[id]; p.until > now {
		data["proposal"] = b.users[p.from].name
		data["expires"] = p.until
	}
	_ = u.session.Send(proto.CmdS2CMarriage, seq, data)
}
func (b *friendBook) eligible(id, k, now int64) string {
	u, v := b.users[id], b.users[k]
	if id == k || v == nil || v.session == nil || u == nil || u.session == nil {
		return "请选择在线好友"
	}
	p := u.pairs[k]
	if p.Sender != mutual || p.Blocks != 0 || p.Points < b.marriage.Points {
		return "好友亲密度不足"
	}
	if u.level < 50 || v.level < 50 {
		return "双方需达到 50 级"
	}
	for _, i := range []int64{id, k} {
		m := b.bonds[i]
		if m.Partner != 0 {
			return "已有伴侣"
		}
		if m.Remarry > now {
			return "再婚冷却中"
		}
	}
	return ""
}

// Return effects to run after releasing the social lock (broadcast, transfer).
type marriageEffect struct {
	changed      bool
	peer         *World
	session      *net.Session
	announcement string
	jump         *World
	x, y         int
}

func (b *friendBook) marriageAction(w *World, e *Entity, action, name string, now int64, fx *marriageEffect) string {
	id := e.AccountID
	u := b.users[id]
	u.observe(e)
	m := b.bonds[id]
	c := b.marriage
	changes := map[int64]store.Marriage{}
	cost := 0
	msg, notice := "", ""
	k := m.Partner
	switch action {
	case "info":
		return ""
	case "propose":
		if k != 0 {
			return "已有伴侣"
		}
		for other := range u.pairs {
			if b.users[other].name == name {
				k = other
				break
			}
		}
		if k == 0 {
			return "请选择在线好友"
		}
		if err := b.eligible(id, k, now); err != "" {
			return err
		}
		if b.offers[k].until > now {
			return "对方有待处理的求婚"
		}
		b.offers[k] = proposal{id, now + 120}
		b.pushMarriage(k, 0, u.name+" 向你求婚，请在好友 · 姻缘中答复", now)
		return "求婚已送达，有效期两分钟"
	case "decline", "accept":
		p := b.offers[id]
		k = p.from
		if k == 0 || p.until <= now || b.users[k].name != name {
			return "求婚已失效"
		}
		if u.pairs[k].Sender != mutual {
			delete(b.offers, id)
			return "求婚已失效"
		}
		if action == "decline" {
			delete(b.offers, id)
			b.pushMarriage(k, 0, u.name+" 婉拒了求婚", now)
			return "已婉拒"
		}
		if err := b.eligible(id, k, now); err != "" {
			return err
		}
		cost = c.Wedding
		changes[id] = store.Marriage{Partner: k, Name: name, Since: now, Title: c.Recipient}
		changes[k] = store.Marriage{Partner: id, Name: u.name, Since: now, Title: c.Proposer}
		msg = "喜结良缘"
		notice = msg
	case "divorce":
		if k == 0 || name != m.Name {
			return "伴侣信息已变化"
		}
		if now < m.Since+c.Wait {
			return "离婚冷却中"
		}
		cost = c.Divorce
		changes[id] = store.Marriage{Remarry: now + c.Remarry}
		changes[k] = changes[id]
		msg = "姻缘已解除"
		notice = msg
	case "claim":
		if k == 0 || now < m.Since+(m.Claimed+1)*c.Days*86400 {
			return "尚未到纪念日"
		}
		m.Claimed++
		cost = -c.Reward
		changes[id] = m
		msg = fmt.Sprintf("纪念日奖励 · %d 金币", c.Reward)
	case "teleport":
		v := b.users[k]
		if k == 0 || v == nil || v.session == nil || v.world == nil || v.dead || u.pairs[k].Blocks != 0 {
			return "伴侣暂不可传送"
		}
		if now < m.NextJump {
			return "传送冷却中"
		}
		to := v.world
		def, ok := w.realm.defs[to.mapID]
		if !ok || w.instance || to.instance || def.Instance || def.DirectEntryOnly || e.Dead || e.Level < def.MinLevel || !to.terrain.IsWalkable(v.x, v.y) {
			return "当前无法传送"
		}
		m.NextJump = now + c.Jump
		changes[id] = m
		fx.x, fx.y = v.x, v.y
		msg = "同心传送"
	default:
		return "操作无效"
	}
	if e.Gold < cost {
		return msgNotEnoughGold
	}
	// Instance snapshots acquire the realm routing lock; don't nest that under friends.
	if w.instance {
		return msgInEvent
	}
	data := w.snapshotPlayer(e)
	data.Gold -= cost
	if err := b.db.SaveMarriage(data, changes); err != nil {
		return friendError(err)
	}
	e.Gold = data.Gold
	for i, row := range changes {
		b.bonds[i] = row
	}
	if action == "teleport" {
		fx.jump = b.users[k].world
	}
	if len(changes) == 2 {
		delete(b.offers, id)
		delete(b.offers, k)
		if action == "accept" {
			for target, offer := range b.offers {
				if offer.from == id || offer.from == k {
					delete(b.offers, target)
					b.pushMarriage(target, 0, "", now)
				}
			}
			fx.announcement = fmt.Sprintf("恭喜 %s 与 %s 喜结良缘，永结同心！", name, u.name)
		}
		fx.changed = true
		if v := b.users[k]; v != nil {
			fx.peer, fx.session = v.world, v.session
		}
		b.pushMarriage(k, 0, notice, now)
	}
	return msg
}
func (w *World) onMarriage(s *net.Session, f proto.Frame) {
	var q struct{ Action, Name string }
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil {
			return
		}
		b := w.realm.friends
		if b == nil || b.marriage.Days == 0 {
			w.send(e, proto.CmdS2CMarriage, f.Seq, map[string]string{"msg": "姻缘暂未开放"})
			return
		}
		var fx marriageEffect
		gold := e.Gold
		now := time.Now().Unix()
		func() {
			b.Lock()
			defer b.Unlock()
			msg := b.marriageAction(w, e, q.Action, strings.TrimSpace(q.Name), now, &fx)
			b.pushMarriage(e.AccountID, f.Seq, msg, now)
		}()
		if gold != e.Gold {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
		if fx.changed {
			w.broadcastTitle(e)
			if fx.session != nil {
				fx.peer.post(func(other *World) {
					if peer := other.playerOf(fx.session); peer != nil {
						other.broadcastTitle(peer)
					}
				})
			}
		}
		if fx.announcement != "" {
			w.announce(fx.announcement, "marriage")
		}
		if fx.jump != nil {
			if fx.jump != w {
				w.transfer(e, fx.jump, fx.x, fx.y)
			} else {
				w.jumpLocal(e, fx.x, fx.y)
			}
		}
	})
}

func (w *World) jumpLocal(e *Entity, x, y int) {
	e.setPath(nil, false)
	if e.race != nil { // Same-map teleport bypasses removePlayer.
		e.race = nil
		w.sendMounts(e, 0, "传送中止竞速")
	}
	e.X, e.Y = x, y
	entered, left := w.grid.Move(e.ID, e.X, e.Y)
	w.emitVisibility(e, entered, left)
	w.broadcastAt(e.X, e.Y, proto.CmdS2CAOIspawn, proto.AOISpawn{Entities: w.snapshots([]int64{e.ID})})
	w.reportMarriage(e)
}
